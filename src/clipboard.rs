// Clipboard history, shown on the Shelf page: the last text copies and pictures, newest first, kept
// in memory only. Clicking one copies it again (the user pastes it themselves).
//
// Copies that apps mark as private (password managers set the standard "don't keep in clipboard
// history" formats) are kept too, but as *secret*: the UI shows dots until the user reveals one,
// the "Copied" notification never shows them, and copying one again re-marks it private so other
// clipboard managers (and Windows' own Win+V history) still skip it. A private picture isn't kept.
//
// Pictures: the main thread only copies the clipboard's bytes out (`read_image`, quick); reading,
// hashing and shrinking them happens on a worker (`decode`). Each is kept as PNG (what copying it
// back, a file on the Shelf or a drag-out need) with a small thumbnail for the list, and the
// pictures together are capped (`MAX_IMAGES`, `MAX_IMAGE_BYTES`): the oldest go first.
use chrono::{DateTime, Local};
use std::collections::VecDeque;
use std::sync::Arc;
use windows::core::w;
use windows::Win32::Foundation::{HANDLE, HGLOBAL, HWND};
use windows::Win32::System::DataExchange::{
    CloseClipboard, EmptyClipboard, GetClipboardData, IsClipboardFormatAvailable, OpenClipboard,
    RegisterClipboardFormatW, SetClipboardData,
};
use windows::Win32::System::Memory::{
    GlobalAlloc, GlobalLock, GlobalSize, GlobalUnlock, GMEM_MOVEABLE,
};

pub const MAX_ENTRIES: usize = 40;
/// Longer copies are kept cut to this many characters (a log file pasted whole isn't history).
pub const MAX_CHARS: usize = 20_000;
/// What a secret looks like on screen
pub const MASK: &str = "••••••••";

const CF_UNICODETEXT: u32 = 13;
const CF_DIB: u32 = 8;

/// The most pictures kept, and their PNGs' size together: past either, the oldest go.
pub const MAX_IMAGES: usize = 12;
pub const MAX_IMAGE_BYTES: usize = 48 * 1024 * 1024;
/// A picture bigger than this isn't kept (a huge scan would take seconds to read and shrink).
const MAX_IMAGE_PIXELS: u64 = 40_000_000;
/// The list's thumbnail fits in this box (px), about twice what the card shows.
const THUMB_W: u32 = 360;
const THUMB_H: u32 = 240;

/// A picture copied to the clipboard.
pub struct ClipImage {
    /// the whole picture, as PNG
    pub png: Vec<u8>,
    pub width: u32,
    pub height: u32,
    /// small, for the list (`image://flux/clip/<id>`)
    pub thumb: Arc<crate::gfx::BgraImage>,
    /// tells pictures apart: copying the same one again moves it to the front
    pub hash: u64,
}

impl std::fmt::Debug for ClipImage {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "ClipImage({}x{}, {} bytes)", self.width, self.height, self.png.len())
    }
}

/// The clipboard's picture as copied out of it, before it's read (`decode`, on a worker).
pub enum RawImage {
    /// the "PNG" format browsers, screenshot tools and Office put up (alpha kept)
    Png(Vec<u8>),
    /// CF_DIB: a BMP without its file header (Windows makes one from any bitmap)
    Dib(Vec<u8>),
}

#[derive(Clone, Debug)]
pub struct ClipEntry {
    /// stable for the entry's life: the UI addresses entries by it (indices shift on every copy)
    pub id: u64,
    /// the text ("" for a picture)
    pub text: String,
    /// marked private by the app that copied it (a password): shown as dots until revealed
    pub secret: bool,
    /// the user pressed the eye on it (forgotten again when the island closes)
    pub revealed: bool,
    pub at: DateTime<Local>,
    /// a picture instead of text
    pub image: Option<Arc<ClipImage>>,
}

impl ClipEntry {
    /// For a card: the first `max_lines` lines (each trimmed, blank ones dropped), cut at `max`
    /// characters overall. A secret that isn't revealed is only dots.
    pub fn preview(&self, max: usize, max_lines: usize) -> String {
        if self.secret && !self.revealed {
            return MASK.to_string();
        }
        let lines: Vec<String> = self
            .text
            .lines()
            .map(|l| l.split_whitespace().collect::<Vec<_>>().join(" "))
            .filter(|l| !l.is_empty())
            .take(max_lines)
            .collect();
        let joined = lines.join("\n");
        if joined.chars().count() > max {
            joined.chars().take(max).collect::<String>() + "…"
        } else {
            joined
        }
    }

    pub fn line_count(&self) -> usize {
        self.text.trim_end().lines().count().max(1)
    }

    /// "now", "5 min ago", "2 h ago", "Mon 4 Dec"
    pub fn ago(&self, now: DateTime<Local>) -> String {
        let secs = (now - self.at).num_seconds().max(0);
        match secs {
            0..=59 => "now".into(),
            60..=3599 => format!("{} min ago", secs / 60),
            3600..=86_399 => format!("{} h ago", secs / 3600),
            _ => self.at.format("%a %-d %b").to_string(),
        }
    }
}

/// One line for the "Copied" notification: folded whitespace, cut at `max`; dots for a secret.
pub fn summary(text: &str, secret: bool, max: usize) -> String {
    if secret {
        return MASK.to_string();
    }
    let single = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if single.chars().count() > max {
        single.chars().take(max).collect::<String>() + "…"
    } else {
        single
    }
}

#[derive(Default)]
pub struct ClipHistory {
    items: VecDeque<ClipEntry>,
    next_id: u64,
}

impl ClipHistory {
    pub fn new() -> Self {
        Self::default()
    }

    /// Adds a copy at the front; copying something already in the list moves it to the front
    /// instead of keeping two (and once a text was seen as a secret it stays one). Returns whether
    /// the list changed.
    pub fn push(&mut self, text: String, secret: bool, at: DateTime<Local>) -> bool {
        if text.trim().is_empty() {
            return false;
        }
        let text: String = if text.chars().count() > MAX_CHARS {
            text.chars().take(MAX_CHARS).collect()
        } else {
            text
        };
        if let Some(pos) = self.items.iter().position(|e| e.image.is_none() && e.text == text) {
            let became_secret = secret && !self.items[pos].secret;
            if pos == 0 && !became_secret {
                return false;
            }
            if let Some(mut e) = self.items.remove(pos) {
                e.at = at;
                e.secret |= secret;
                self.items.push_front(e);
            }
            return true;
        }
        self.next_id += 1;
        self.items.push_front(ClipEntry {
            id: self.next_id,
            text,
            secret,
            revealed: false,
            at,
            image: None,
        });
        self.items.truncate(MAX_ENTRIES);
        true
    }

    /// Adds a picture at the front; the same picture again moves to the front instead. The oldest
    /// pictures go once there are too many or they take too much memory (the newest always stays).
    /// Returns whether the list changed.
    pub fn push_image(&mut self, img: Arc<ClipImage>, at: DateTime<Local>) -> bool {
        if let Some(pos) = self.items.iter().position(|e| e.image.as_ref().is_some_and(|i| i.hash == img.hash)) {
            if pos == 0 {
                return false;
            }
            if let Some(mut e) = self.items.remove(pos) {
                e.at = at;
                self.items.push_front(e);
            }
            return true;
        }
        self.next_id += 1;
        self.items.push_front(ClipEntry {
            id: self.next_id,
            text: String::new(),
            secret: false,
            revealed: false,
            at,
            image: Some(img),
        });
        self.items.truncate(MAX_ENTRIES);
        // newest first: keep pictures while both limits allow
        let (mut count, mut bytes) = (0usize, 0usize);
        self.items.retain(|e| match &e.image {
            None => true,
            Some(i) => {
                count += 1;
                bytes += i.png.len();
                count == 1 || (count <= MAX_IMAGES && bytes <= MAX_IMAGE_BYTES)
            }
        });
        true
    }

    /// The pictures' thumbnails, by entry id (for the image store).
    pub fn thumbs(&self) -> Vec<(u64, Arc<crate::gfx::BgraImage>)> {
        self.items
            .iter()
            .filter_map(|e| e.image.as_ref().map(|i| (e.id, Arc::clone(&i.thumb))))
            .collect()
    }

    pub fn by_id(&self, id: u64) -> Option<&ClipEntry> {
        self.items.iter().find(|e| e.id == id)
    }

    /// Shows / hides a secret. Returns whether anything changed.
    pub fn toggle_reveal(&mut self, id: u64) -> bool {
        match self.items.iter_mut().find(|e| e.id == id && e.secret) {
            Some(e) => {
                e.revealed = !e.revealed;
                true
            }
            None => false,
        }
    }

    /// Hides every revealed secret again. Returns whether any was showing.
    pub fn hide_all(&mut self) -> bool {
        let mut any = false;
        for e in self.items.iter_mut().filter(|e| e.revealed) {
            e.revealed = false;
            any = true;
        }
        any
    }

    pub fn remove_id(&mut self, id: u64) -> bool {
        match self.items.iter().position(|e| e.id == id) {
            Some(pos) => self.items.remove(pos).is_some(),
            None => false,
        }
    }

    pub fn clear(&mut self) {
        self.items.clear();
    }

    /// Forgets every picture. Returns whether there was one.
    pub fn remove_images(&mut self) -> bool {
        let before = self.items.len();
        self.items.retain(|e| e.image.is_none());
        self.items.len() != before
    }

    pub fn len(&self) -> usize {
        self.items.len()
    }

    pub fn iter(&self) -> impl Iterator<Item = &ClipEntry> {
        self.items.iter()
    }
}

/// The formats password managers (and Windows) use to say "keep this out of clipboard history".
struct PrivateFormats {
    exclude: u32,
    viewer_ignore: u32,
    can_include: u32,
    cloud: u32,
}

fn private_formats() -> PrivateFormats {
    unsafe {
        PrivateFormats {
            exclude: RegisterClipboardFormatW(w!("ExcludeClipboardContentFromMonitorProcessing")),
            viewer_ignore: RegisterClipboardFormatW(w!("Clipboard Viewer Ignore")),
            can_include: RegisterClipboardFormatW(w!("CanIncludeInClipboardHistory")),
            cloud: RegisterClipboardFormatW(w!("CanUploadToCloudClipboard")),
        }
    }
}

/// The clipboard's text and whether the app that copied it marked it private (a password).
/// None when there's no text.
pub fn read_text() -> Option<(String, bool)> {
    unsafe {
        if IsClipboardFormatAvailable(CF_UNICODETEXT).is_err() {
            return None;
        }
        if OpenClipboard(HWND::default()).is_err() {
            return None;
        }
        let secret = marked_private();
        let mut out = None;
        if let Ok(h) = GetClipboardData(CF_UNICODETEXT) {
            let g = HGLOBAL(h.0);
            let ptr = GlobalLock(g) as *const u16;
            if !ptr.is_null() {
                // never read past the block, even when it isn't NUL-terminated
                let cap = (GlobalSize(g) / 2).min(MAX_CHARS * 2 + 2);
                let mut len = 0usize;
                while len < cap && *ptr.add(len) != 0 {
                    len += 1;
                }
                let s = String::from_utf16_lossy(std::slice::from_raw_parts(ptr, len));
                let _ = GlobalUnlock(g);
                if !s.trim().is_empty() {
                    out = Some((s.replace("\r\n", "\n"), secret));
                }
            }
        }
        let _ = CloseClipboard();
        out
    }
}

/// Whether the app that copied what's on the clipboard marked it private ("keep it out of
/// clipboard history": a password manager). Call with the clipboard open.
unsafe fn marked_private() -> bool {
    let pf = private_formats();
    if [pf.exclude, pf.viewer_ignore].iter().any(|&f| f != 0 && IsClipboardFormatAvailable(f).is_ok()) {
        return true;
    }
    // a DWORD 0 in either of these means "keep it out of clipboard history"
    for f in [pf.can_include, pf.cloud] {
        if f == 0 || IsClipboardFormatAvailable(f).is_err() {
            continue;
        }
        if let Ok(h) = GetClipboardData(f) {
            let g = HGLOBAL(h.0);
            let p = GlobalLock(g) as *const u32;
            if !p.is_null() {
                let zero = GlobalSize(g) >= 4 && *p == 0;
                let _ = GlobalUnlock(g);
                if zero {
                    return true;
                }
            }
        }
    }
    false
}

fn png_format() -> u32 {
    unsafe { RegisterClipboardFormatW(w!("PNG")) }
}

/// Whether the clipboard holds a picture (a PNG or a bitmap).
pub fn has_image() -> bool {
    unsafe {
        let png = png_format();
        (png != 0 && IsClipboardFormatAvailable(png).is_ok()) || IsClipboardFormatAvailable(CF_DIB).is_ok()
    }
}

/// Text that is only a link or a path (what a browser puts beside a copied picture: its address).
/// Beside a picture, the picture is what was copied.
pub fn is_just_an_address(text: &str) -> bool {
    let t = text.trim();
    if t.is_empty() || t.contains(char::is_whitespace) {
        return false;
    }
    let low = t.to_ascii_lowercase();
    low.starts_with("http://") || low.starts_with("https://") || low.starts_with("data:") || low.starts_with("file:")
}

/// Copies the clipboard's picture out (quick: a copy of its bytes; reading it is `decode`'s job).
/// None when there's no picture, or the app that copied it marked it private.
pub fn read_image() -> Option<RawImage> {
    unsafe {
        let png = png_format();
        let has_png = png != 0 && IsClipboardFormatAvailable(png).is_ok();
        if !has_png && IsClipboardFormatAvailable(CF_DIB).is_err() {
            return None;
        }
        if OpenClipboard(HWND::default()).is_err() {
            return None;
        }
        let out = if marked_private() {
            None
        } else {
            let fmt = if has_png { png } else { CF_DIB };
            let mut bytes = None;
            if let Ok(h) = GetClipboardData(fmt) {
                let g = HGLOBAL(h.0);
                let p = GlobalLock(g) as *const u8;
                if !p.is_null() {
                    let n = GlobalSize(g);
                    // (a picture past a quarter GB isn't one to keep)
                    if n > 0 && n < 256 * 1024 * 1024 {
                        bytes = Some(std::slice::from_raw_parts(p, n).to_vec());
                    }
                    let _ = GlobalUnlock(g);
                }
            }
            bytes.map(|b| if has_png { RawImage::Png(b) } else { RawImage::Dib(b) })
        };
        let _ = CloseClipboard();
        out
    }
}

/// A DIB (CF_DIB) with a BMP file header in front, so the BMP reader takes every kind Windows makes
/// (bit fields, palettes, top-down, V5 headers).
fn dib_as_bmp(dib: &[u8]) -> Option<Vec<u8>> {
    if dib.len() < 40 {
        return None;
    }
    let u32_at = |o: usize| u32::from_le_bytes([dib[o], dib[o + 1], dib[o + 2], dib[o + 3]]);
    let header = u32_at(0) as usize;
    let bpp = u16::from_le_bytes([dib[14], dib[15]]) as usize;
    let compression = u32_at(16);
    let colors_used = u32_at(32) as usize;
    if header < 40 || header > dib.len() {
        return None;
    }
    // masks after a plain 40-byte header (BI_BITFIELDS: 3, BI_ALPHABITFIELDS: 4)
    let masks = match (header, compression) {
        (40, 3) => 12,
        (40, 6) => 16,
        _ => 0,
    };
    let palette = if bpp <= 8 { (if colors_used > 0 { colors_used } else { 1usize << bpp }) * 4 } else { colors_used * 4 };
    let pixels_at = 14 + header + masks + palette;
    let mut bmp = Vec::with_capacity(14 + dib.len());
    bmp.extend_from_slice(b"BM");
    bmp.extend_from_slice(&((14 + dib.len()) as u32).to_le_bytes());
    bmp.extend_from_slice(&0u32.to_le_bytes());
    bmp.extend_from_slice(&(pixels_at as u32).to_le_bytes());
    bmp.extend_from_slice(dib);
    Some(bmp)
}

fn encode_png(rgba: &image::RgbaImage) -> Option<Vec<u8>> {
    use image::codecs::png::{CompressionType, FilterType, PngEncoder};
    use image::ImageEncoder;
    let mut out = Vec::new();
    PngEncoder::new_with_quality(&mut out, CompressionType::Fast, FilterType::Adaptive)
        .write_image(rgba.as_raw(), rgba.width(), rgba.height(), image::ExtendedColorType::Rgba8)
        .ok()?;
    Some(out)
}

/// Reads a copied picture: its PNG, a thumbnail and a hash. Slow for a big one: on a worker.
pub fn decode(raw: RawImage) -> Option<ClipImage> {
    let (img, png) = match raw {
        RawImage::Png(bytes) => (image::load_from_memory_with_format(&bytes, image::ImageFormat::Png).ok()?, Some(bytes)),
        RawImage::Dib(dib) => (image::load_from_memory_with_format(&dib_as_bmp(&dib)?, image::ImageFormat::Bmp).ok()?, None),
    };
    let (width, height) = (img.width(), img.height());
    if width == 0 || height == 0 || width as u64 * height as u64 > MAX_IMAGE_PIXELS {
        return None;
    }
    let rgba = img.to_rgba8();
    let hash = {
        use std::hash::{Hash, Hasher};
        let mut h = std::collections::hash_map::DefaultHasher::new();
        (width, height).hash(&mut h);
        rgba.as_raw().hash(&mut h);
        h.finish()
    };
    let png = match png {
        Some(p) => p,
        None => encode_png(&rgba)?,
    };
    let scale = (THUMB_W as f64 / width as f64).min(THUMB_H as f64 / height as f64).min(1.0);
    let (tw, th) = (((width as f64 * scale).round() as u32).max(1), ((height as f64 * scale).round() as u32).max(1));
    let small = if scale < 1.0 { image::imageops::thumbnail(&rgba, tw, th) } else { rgba };
    let thumb = crate::gfx::BgraImage::from_rgba8(small.width(), small.height(), small.as_raw())?;
    Some(ClipImage { png, width, height, thumb: Arc::new(thumb), hash })
}

/// Puts a kept picture back on the clipboard: as PNG (apps that keep transparency take it) and as
/// a bitmap (everything else). Reads the PNG: call it off the main thread for a big one.
pub fn write_image(png: &[u8]) -> bool {
    let Ok(img) = image::load_from_memory_with_format(png, image::ImageFormat::Png) else {
        return false;
    };
    let rgba = img.to_rgba8();
    let (w, h) = (rgba.width(), rgba.height());
    // BITMAPINFOHEADER, 32 bits a pixel, bottom-up rows (what every app reads)
    let mut dib = Vec::with_capacity(40 + (w * h * 4) as usize);
    dib.extend_from_slice(&40u32.to_le_bytes());
    dib.extend_from_slice(&(w as i32).to_le_bytes());
    dib.extend_from_slice(&(h as i32).to_le_bytes());
    dib.extend_from_slice(&1u16.to_le_bytes());
    dib.extend_from_slice(&32u16.to_le_bytes());
    dib.extend_from_slice(&0u32.to_le_bytes()); // BI_RGB
    dib.extend_from_slice(&(w * h * 4).to_le_bytes());
    dib.extend_from_slice(&[0u8; 16]); // resolution, colors used / important
    for y in (0..h).rev() {
        for x in 0..w {
            let p = rgba.get_pixel(x, y).0;
            dib.extend_from_slice(&[p[2], p[1], p[0], p[3]]);
        }
    }
    unsafe {
        if OpenClipboard(HWND::default()).is_err() {
            return false;
        }
        let _ = EmptyClipboard();
        set_global(CF_DIB, &dib);
        let fmt = png_format();
        if fmt != 0 {
            set_global(fmt, png);
        }
        let _ = CloseClipboard();
    }
    true
}

unsafe fn set_global(fmt: u32, bytes: &[u8]) {
    if let Ok(hmem) = GlobalAlloc(GMEM_MOVEABLE, bytes.len().max(1)) {
        let ptr = GlobalLock(hmem) as *mut u8;
        if !ptr.is_null() {
            std::ptr::copy_nonoverlapping(bytes.as_ptr(), ptr, bytes.len());
            let _ = GlobalUnlock(hmem);
            let _ = SetClipboardData(fmt, HANDLE(hmem.0));
        }
    }
}

/// Puts a history entry back on the clipboard. A secret goes back marked private, as the password
/// manager had it, so Win+V history and other clipboard tools keep skipping it.
pub fn write(text: &str, secret: bool) {
    unsafe {
        if OpenClipboard(HWND::default()).is_err() {
            return;
        }
        let _ = EmptyClipboard();
        let wide: Vec<u8> = text
            .replace('\n', "\r\n")
            .encode_utf16()
            .chain(std::iter::once(0))
            .flat_map(|u| u.to_le_bytes())
            .collect();
        set_global(CF_UNICODETEXT, &wide);
        if secret {
            let pf = private_formats();
            if pf.exclude != 0 {
                set_global(pf.exclude, &[0]);
            }
            for f in [pf.can_include, pf.cloud] {
                if f != 0 {
                    set_global(f, &0u32.to_le_bytes());
                }
            }
        }
        let _ = CloseClipboard();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn t(min: i64) -> DateTime<Local> {
        Local::now() - chrono::Duration::minutes(min)
    }

    fn texts(h: &ClipHistory) -> Vec<String> {
        h.iter().map(|e| e.text.clone()).collect()
    }

    #[test]
    fn recopying_moves_to_front_without_duplicates() {
        let mut h = ClipHistory::new();
        assert!(h.push("one".into(), false, t(3)));
        assert!(h.push("two".into(), false, t(2)));
        assert!(!h.push("two".into(), false, t(1)), "same as the newest: no change");
        let id_one = h.iter().nth(1).unwrap().id;
        assert!(h.push("one".into(), false, t(0)));
        assert_eq!(texts(&h), ["one", "two"]);
        assert_eq!(h.iter().next().unwrap().id, id_one, "moving keeps the id");
        assert!(!h.push("   \n ".into(), false, t(0)));
    }

    #[test]
    fn keeps_only_the_newest() {
        let mut h = ClipHistory::new();
        for i in 0..(MAX_ENTRIES + 5) {
            h.push(format!("clip {i}"), false, t(0));
        }
        assert_eq!(h.len(), MAX_ENTRIES);
        assert_eq!(texts(&h)[0], format!("clip {}", MAX_ENTRIES + 4));
    }

    #[test]
    fn secrets_stay_hidden_until_revealed() {
        let mut h = ClipHistory::new();
        h.push("hunter2".into(), true, t(0));
        let id = h.iter().next().unwrap().id;
        assert_eq!(h.by_id(id).unwrap().preview(100, 3), MASK);
        assert!(h.toggle_reveal(id));
        assert_eq!(h.by_id(id).unwrap().preview(100, 3), "hunter2");
        assert!(h.hide_all());
        assert_eq!(h.by_id(id).unwrap().preview(100, 3), MASK);
        assert!(!h.hide_all());
        // copying it back (now without the private flag) keeps it a secret
        h.push("other".into(), false, t(0));
        h.push("hunter2".into(), false, t(0));
        assert!(h.iter().next().unwrap().secret);
        // plain text can't be "revealed"
        let other = h.iter().find(|e| e.text == "other").unwrap().id;
        assert!(!h.toggle_reveal(other));
        // seen as a secret later: becomes one
        h.push("other".into(), true, t(0));
        assert!(h.iter().next().unwrap().secret);
    }

    #[test]
    fn remove_by_id() {
        let mut h = ClipHistory::new();
        h.push("a".into(), false, t(1));
        h.push("b".into(), false, t(0));
        let id_a = h.iter().find(|e| e.text == "a").unwrap().id;
        assert!(h.remove_id(id_a));
        assert!(!h.remove_id(id_a));
        assert_eq!(texts(&h), ["b"]);
    }

    #[test]
    fn previews_and_summaries() {
        let e = ClipEntry {
            id: 1,
            text: "a\n\n  b\tc\nd\ne".into(),
            secret: false,
            revealed: false,
            at: t(0),
            image: None,
        };
        assert_eq!(e.preview(100, 3), "a\nb c\nd");
        assert_eq!(e.line_count(), 5);
        assert_eq!(e.preview(3, 3), "a\nb…");
        assert_eq!(summary("x  y\nz", false, 10), "x y z");
        assert_eq!(summary("secret", true, 10), MASK);
    }

    fn picture(w: u32, h: u32, seed: u8) -> Arc<ClipImage> {
        let rgba = image::RgbaImage::from_fn(w, h, |x, y| image::Rgba([seed, x as u8, y as u8, 255]));
        let png = encode_png(&rgba).unwrap();
        Arc::new(decode(RawImage::Png(png)).unwrap())
    }

    #[test]
    fn pictures_are_kept_once_and_capped() {
        let mut h = ClipHistory::new();
        h.push("text".into(), false, t(5));
        let a = picture(8, 4, 1);
        assert!(h.push_image(Arc::clone(&a), t(4)));
        assert!(!h.push_image(picture(8, 4, 1), t(3)), "the same picture again (as newest): no change");
        assert!(h.push_image(picture(8, 4, 2), t(2)));
        assert!(h.push_image(picture(8, 4, 1), t(1)), "copied again: back to the front");
        assert_eq!(h.len(), 3);
        assert_eq!(h.iter().next().unwrap().image.as_ref().unwrap().hash, a.hash);
        // text never matches a picture
        assert!(h.push("".into(), false, t(0)) == false);
        for i in 0..(MAX_IMAGES as u8 + 3) {
            h.push_image(picture(4, 4, 10 + i), t(0));
        }
        assert_eq!(h.iter().filter(|e| e.image.is_some()).count(), MAX_IMAGES);
        assert!(h.iter().any(|e| e.text == "text"), "text isn't pushed out by pictures");
        assert_eq!(h.thumbs().len(), MAX_IMAGES);
    }

    #[test]
    fn a_picture_is_read_from_png_or_a_bitmap() {
        let p = picture(500, 300, 7);
        assert_eq!((p.width, p.height), (500, 300));
        assert!(p.thumb.width <= THUMB_W && p.thumb.height <= THUMB_H);
        assert_eq!(p.thumb.width, 360, "shrunk to fit, keeping its shape");

        // a 2×2 bottom-up 24-bit DIB: blue, green (bottom row), red, white (top row)
        let mut dib = Vec::new();
        dib.extend_from_slice(&40u32.to_le_bytes());
        dib.extend_from_slice(&2i32.to_le_bytes());
        dib.extend_from_slice(&2i32.to_le_bytes());
        dib.extend_from_slice(&1u16.to_le_bytes());
        dib.extend_from_slice(&24u16.to_le_bytes());
        dib.extend_from_slice(&[0u8; 24]);
        dib.extend_from_slice(&[255, 0, 0, 0, 255, 0, 0, 0]); // bottom row (BGR), padded to 8
        dib.extend_from_slice(&[0, 0, 255, 255, 255, 255, 0, 0]); // top row
        let img = decode(RawImage::Dib(dib)).expect("a DIB reads");
        assert_eq!((img.width, img.height), (2, 2));
        let back = image::load_from_memory(&img.png).unwrap().to_rgba8();
        assert_eq!(back.get_pixel(0, 0).0, [255, 0, 0, 255], "top left: red");
        assert_eq!(back.get_pixel(1, 1).0, [0, 255, 0, 255], "bottom right: green");
        assert!(decode(RawImage::Dib(vec![1, 2, 3])).is_none());
    }

    #[test]
    fn a_link_beside_a_picture_is_its_address() {
        assert!(is_just_an_address("https://example.com/cat.png"));
        assert!(is_just_an_address("  data:image/png;base64,AAAA "));
        assert!(!is_just_an_address("look at https://example.com"));
        assert!(!is_just_an_address("123"));
        assert!(!is_just_an_address(""));
    }
}
