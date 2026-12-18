//! Animation moments: each thing the island animates, switched and tuned on its own, the way
//! Hyprland's `animations` section works.
//!
//! In the config file:
//!
//! ```text
//! animations {
//!     # name = on|off [, pace [, curve [, style]]]
//!     bump  = off
//!     pages = on, 0.8, snappy, fade
//! }
//! curves {
//!     snappy = 0.05, 0.9, 0.1, 1.05      # a cubic Bézier: x1, y1, x2, y2
//! }
//! ```
//!
//! The moments form a tree with `global` at the root (`MOMENTS`, parents first). A field left out
//! (or empty) comes from the parent, so `island = on, 1.4` slows the island and every moment under
//! it that sets no pace of its own. A curve passes down only to moments a curve can change (springs
//! and hand-made choreographies keep their own motion); styles belong to one moment and don't pass
//! down. `global = off` is the master switch, the same as `animation:speed = off`.
//!
//! The Settings window's switches write the same lines (`set_on`, action `settings:setMoment`).
//! QML gets the resolved table in the theme slice (`motion.moments`, from `slice`) and reads it
//! through the `Motion` singleton: `Motion.enabled("bump")`, `Motion.dur("shine", 760)`,
//! `Motion.curve("shine", Easing.InOutCubic)`, `Motion.style("pages")`, `Motion.strength("bump")`.

use crate::store::AppSettings;
use serde_json::{json, Map, Value};
use std::collections::BTreeMap;

/// What a moment's fourth field (its style) can be.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Styles {
    None,
    /// One of these words (the first is the usual one, unless a setting picks another).
    Words(&'static [&'static str]),
    /// A strength, `NN%` (100% = as designed, 0 .. 300%).
    Percent,
}

pub struct Moment {
    pub name: &'static str,
    pub parent: Option<&'static str>,
    /// A curve changes it (else it moves on a spring or a hand-timed choreography).
    pub curve: bool,
    pub styles: Styles,
    pub doc: &'static str,
}

macro_rules! m {
    ($name:literal, $parent:expr, $curve:expr, $styles:expr, $doc:literal) => {
        Moment { name: $name, parent: $parent, curve: $curve, styles: $styles, doc: $doc }
    };
}

use Styles::{Percent, Words};

/// Every moment, parents before their children.
pub const MOMENTS: &[Moment] = &[
    m!("global", None, true, Styles::None, "Everything. Off = no animation at all (like speed = off); its pace and curve pass down to the rest"),
    m!("island", Some("global"), true, Words(&["bouncy", "smooth"]), "The island changing shape: opening, closing, resizing for a note. Its usual curve is a spring; any other curve glides instead"),
    m!("hover", Some("island"), false, Styles::None, "The pill growing a little under the pointer and dipping as you press it"),
    m!("bump", Some("island"), false, Percent, "The nudge when a notification or event arrives (or the floating to-do lands back in the island)"),
    m!("shine", Some("island"), true, Styles::None, "Light running along the border as the island opens"),
    m!("morph", Some("island"), true, Styles::None, "Switching between pill and notch, and dropping to the tab over fullscreen apps"),
    m!("ping", Some("island"), true, Percent, "Over fullscreen apps, the tab stretching in a note's color instead of opening (off: it only lights up)"),
    m!("shake", Some("island"), true, Percent, "The shake when a countdown ends"),
    m!("bubbles", Some("island"), false, Styles::None, "The clock and timer bubbles splitting off the pill and merging back"),
    m!("screen", Some("island"), true, Words(&["drop", "fade"]), "Moving to another screen (island:monitor): the island rises into the top edge and drops onto the new screen (fade: it fades out and back in)"),
    m!("pages", Some("global"), true, Words(&["slide", "fade", "stack", "zoom"]), "Going from page to page. Its usual curve is a spring; any other curve glides instead"),
    m!("content", Some("global"), true, Styles::None, "What's inside the island (animation:content_motion is its switch)"),
    m!("cascade", Some("content"), true, Styles::None, "A page's parts arriving one after another as it opens"),
    m!("text", Some("content"), true, Styles::None, "Digits and words rolling as they change, and the line being sung on the pill"),
    m!("track", Some("content"), true, Words(&["slide", "fade"]), "The song in the open island: a new one's artwork, title and color coming in the way you skipped (fade: they only cross-fade), a long title gliding to show its end, and the song's glow behind Home fading in and out as it plays and pauses"),
    m!("pill", Some("content"), true, Styles::None, "The closed island's content gliding in from its ends when what it shows changes"),
    m!("fly", Some("content"), false, Styles::None, "Home's clock shrinking into the closed pill's clock as the island closes"),
    m!("notifications", Some("content"), true, Words(&["slide", "fade"]), "A note's or event's content coming in, and its counter popping when another message stacks on it"),
    m!("effects", Some("global"), true, Styles::None, "Little extras"),
    m!("confetti", Some("effects"), false, Percent, "Party confetti (a stronger style throws more)"),
    m!("lightshow", Some("effects"), false, Percent, "The secret's light show: stage beams on flickering dimmers sweeping out from under the island, a lightning storm, strobe hits on the beat of the song that's playing (never more than three flashes a second; a stronger style is brighter; off: only confetti)"),
    m!("charging", Some("effects"), true, Styles::None, "The battery filling up on the charging note, and the shine running through it"),
    m!("drop", Some("effects"), false, Styles::None, "The marching outline and bobbing arrow while a file is dragged over the island"),
];

/// Curves every moment can use by name; `default` is the moment's own. QML's `Motion.curve` maps
/// the same names to Qt's easing types: keep the two lists in step.
pub const BUILTIN_CURVES: &[(&str, &str)] = &[
    ("default", "the moment's own curve (or spring)"),
    ("linear", "the same speed all the way"),
    ("ease_in", "starts slowly"),
    ("ease_out", "ends slowly"),
    ("ease_in_out", "slow at both ends"),
    ("soft", "a long, soft landing"),
    ("sine", "gentle at both ends"),
    ("expo", "a quick start and a long tail"),
    ("overshoot", "goes a little past, then settles back"),
    ("bounce", "bounces as it lands"),
    ("elastic", "wobbles as it lands"),
];

pub fn find(name: &str) -> Option<&'static Moment> {
    MOMENTS.iter().find(|m| m.name.eq_ignore_ascii_case(name))
}

/// A curve name the user may define in `curves` (not a built-in one).
pub fn valid_curve_name(name: &str) -> Result<(), String> {
    if name.is_empty()
        || name.len() > 32
        || !name.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err(format!("`{}` can't be a curve's name (letters, digits, - and _)", name));
    }
    if BUILTIN_CURVES.iter().any(|(n, _)| n.eq_ignore_ascii_case(name)) {
        return Err(format!("`{}` is a built-in curve: pick another name", name));
    }
    Ok(())
}

/// `x1, y1, x2, y2` of a cubic Bézier from (0,0) to (1,1), like CSS's cubic-bezier() and
/// Hyprland's `bezier`. The x values stay within 0..1; the y values may overshoot.
pub fn parse_bezier(raw: &str) -> Result<[f64; 4], String> {
    let nums: Vec<f64> = raw
        .split(',')
        .map(|p| p.trim().parse::<f64>().ok().filter(|f| f.is_finite()))
        .collect::<Option<Vec<f64>>>()
        .ok_or_else(|| format!("`{}` isn't four numbers (x1, y1, x2, y2)", raw.trim()))?;
    if nums.len() != 4 {
        return Err(format!("a curve is four numbers (x1, y1, x2, y2), found {}", nums.len()));
    }
    if !(0.0..=1.0).contains(&nums[0]) || !(0.0..=1.0).contains(&nums[2]) {
        return Err("a curve's x1 and x2 are between 0 and 1".into());
    }
    if nums[1].abs() > 4.0 || nums[3].abs() > 4.0 {
        return Err("a curve's y1 and y2 are between -4 and 4".into());
    }
    Ok([nums[0], nums[1], nums[2], nums[3]])
}

/// One moment's line, as written: every field may be left out (inherited).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Spec {
    pub on: Option<bool>,
    pub pace: Option<f64>,
    /// a built-in curve or one from `curves`, lower case; "default" = the moment's own
    pub curve: Option<String>,
    pub style: Option<String>,
}

pub const PACE_MIN: f64 = 0.1;
pub const PACE_MAX: f64 = 5.0;

impl Spec {
    /// Reads `on|off [, pace [, curve [, style]]]` for `m`. `curve_known` says whether a curve name
    /// exists (built-in names always do).
    pub fn parse(m: &Moment, raw: &str, curve_known: &dyn Fn(&str) -> bool) -> Result<Spec, String> {
        let fields: Vec<&str> = raw.split(',').map(str::trim).collect();
        if fields.len() > 4 {
            return Err(format!(
                "`{}` has more than four values (on|off, pace, curve, style)",
                raw.trim()
            ));
        }
        let get = |i: usize| fields.get(i).copied().filter(|f| !f.is_empty());
        let mut spec = Spec::default();
        if let Some(f) = get(0) {
            spec.on = Some(match f.to_ascii_lowercase().as_str() {
                "on" | "true" | "yes" | "1" => true,
                "off" | "false" | "no" | "0" => false,
                _ => return Err(format!("`{}` isn't on or off", f)),
            });
        }
        if let Some(f) = get(1) {
            let n = f
                .trim_end_matches(['x', 'X'])
                .trim()
                .parse::<f64>()
                .ok()
                .filter(|n| n.is_finite() && (PACE_MIN..=PACE_MAX).contains(n))
                .ok_or_else(|| {
                    format!("pace `{}` isn't a number from 0.1 to 5 (1 = as designed, 2 = twice as long)", f)
                })?;
            spec.pace = Some(n);
        }
        if let Some(f) = get(2) {
            let c = f.to_ascii_lowercase();
            if c != "default" && !m.curve {
                return Err(format!(
                    "`{}` keeps its own motion: a curve doesn't change it (leave the curve empty)",
                    m.name
                ));
            }
            if !BUILTIN_CURVES.iter().any(|(n, _)| *n == c) && !curve_known(&c) {
                let all: Vec<&str> = BUILTIN_CURVES.iter().map(|(n, _)| *n).collect();
                return Err(format!(
                    "unknown curve `{}` (one of: {}, or one you define in `curves`)",
                    f,
                    all.join(", ")
                ));
            }
            spec.curve = Some(c);
        }
        if let Some(f) = get(3) {
            let low = f.to_ascii_lowercase();
            spec.style = Some(match m.styles {
                Styles::None => return Err(format!("`{}` has no styles", m.name)),
                Styles::Words(words) => {
                    if !words.contains(&low.as_str()) {
                        return Err(format!("`{}` isn't a style of `{}` ({})", f, m.name, words.join(" | ")));
                    }
                    low
                }
                Styles::Percent => {
                    let n = low
                        .trim_end_matches('%')
                        .trim()
                        .parse::<f64>()
                        .ok()
                        .filter(|n| n.is_finite() && (0.0..=300.0).contains(n))
                        .ok_or_else(|| format!("`{}` isn't a strength from 0% to 300%", f))?;
                    let r = (n * 10.0).round() / 10.0;
                    if r.fract() == 0.0 { format!("{}%", r as i64) } else { format!("{}%", r) }
                }
            });
        }
        Ok(spec)
    }

    /// The line as the config file writes it: empty trailing fields left out.
    pub fn to_line(&self) -> String {
        let mut f = vec![
            self.on.map(|b| if b { "on" } else { "off" }.to_string()).unwrap_or_default(),
            self.pace.map(fmt_num).unwrap_or_default(),
            self.curve.clone().unwrap_or_default(),
            self.style.clone().unwrap_or_default(),
        ];
        while f.last().is_some_and(|s| s.is_empty()) {
            f.pop();
        }
        f.join(", ")
    }
}

fn fmt_num(n: f64) -> String {
    let r = (n * 1000.0).round() / 1000.0;
    if r.fract() == 0.0 {
        format!("{:.1}", r)
    } else {
        r.to_string()
    }
}

/// Reads a stored line leniently (settings.json, or a curve the file no longer defines): what
/// can't be read is left to the parent.
fn spec_of(s: &AppSettings, m: &Moment) -> Spec {
    let Some(raw) = s.animations.get(m.name) else {
        return Spec::default();
    };
    Spec::parse(m, raw, &|_| true).unwrap_or_default()
}

/// Settings.json may hold lines written by hand or by an older version: keep the readable ones,
/// in their written form (curve names aren't checked here: the file's `curves` come later).
pub fn normalize(map: &mut BTreeMap<String, String>) {
    let old = std::mem::take(map);
    for (name, raw) in old {
        if let Some(m) = find(&name) {
            if let Ok(spec) = Spec::parse(m, &raw, &|_| true) {
                map.insert(m.name.to_string(), spec.to_line());
            }
        }
    }
}

/// Switches one moment on or off, keeping the rest of its line (the Settings window's switches).
pub fn set_on(map: &mut BTreeMap<String, String>, name: &str, on: bool) -> bool {
    let Some(m) = find(name) else {
        return false;
    };
    let mut spec = map
        .get(m.name)
        .and_then(|raw| Spec::parse(m, raw, &|_| true).ok())
        .unwrap_or_default();
    spec.on = Some(on);
    map.insert(m.name.to_string(), spec.to_line());
    true
}

/// Sets a moment's whole line (`--ipc set animations:<name> <line>`); an empty line removes it.
pub fn set_line(
    map: &mut BTreeMap<String, String>,
    curves: &BTreeMap<String, [f64; 4]>,
    name: &str,
    raw: &str,
) -> Result<(), String> {
    let m = find(name).ok_or_else(|| unknown_moment(name))?;
    if raw.trim().is_empty() {
        map.remove(m.name);
        return Ok(());
    }
    let spec = Spec::parse(m, raw, &|c| curves.contains_key(c))?;
    map.insert(m.name.to_string(), spec.to_line());
    Ok(())
}

pub fn unknown_moment(name: &str) -> String {
    let all: Vec<&str> = MOMENTS.iter().map(|m| m.name).collect();
    format!("unknown animation `{}` (one of: {})", name, all.join(", "))
}

#[derive(Clone, Debug, PartialEq)]
pub enum Curve {
    Named(String),
    Bezier([f64; 4]),
}

/// A moment as it plays: every field filled in from its line, its parents and the settings.
#[derive(Clone, Debug, PartialEq)]
pub struct Resolved {
    pub on: bool,
    /// times its designed length (before the speed setting)
    pub pace: f64,
    /// None = the moment's own curve
    pub curve: Option<Curve>,
    pub style: String,
}

/// The usual style of `m`, which some settings pick.
fn builtin_style(m: &Moment, s: &AppSettings) -> String {
    match (m.name, m.styles) {
        ("island", _) => if s.springy { "bouncy" } else { "smooth" }.to_string(),
        ("pages", _) => ["slide", "fade", "stack", "zoom"].get(s.page_transition as usize).copied().unwrap_or("slide").to_string(),
        (_, Words(w)) => w[0].to_string(),
        (_, Percent) => "100%".to_string(),
        _ => String::new(),
    }
}

/// What's toned down over the settings (`features::comfort`): calm motion, or none at all.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Mods {
    /// No bounces, flashes, shakes or slides: those moments off, the rest smooth and fading.
    pub calm: bool,
    /// No animation at all (like speed = off).
    pub off: bool,
}

/// Moments calm motion turns off: the ones that bounce, flash, shake or pop.
const CALM_OFF: &[&str] = &[
    "hover", "bump", "shine", "ping", "shake", "cascade", "fly", "effects", "confetti", "lightshow", "charging", "drop",
];
/// Curves that overshoot or wobble, which calm motion replaces by the moment's own.
const CALM_NO_CURVE: &[&str] = &["overshoot", "bounce", "elastic"];

/// Calm motion's take on a resolved moment: only ever turned down (off, smooth, fading), never up.
fn calm(name: &str, r: &mut Resolved) {
    if CALM_OFF.contains(&name) {
        r.on = false;
    }
    if matches!(&r.curve, Some(Curve::Named(n)) if CALM_NO_CURVE.contains(&n.as_str())) {
        r.curve = None;
    }
    match name {
        "island" => r.style = "smooth".to_string(),
        "pages" | "track" | "notifications" | "screen" => r.style = "fade".to_string(),
        _ => {}
    }
}

/// Every moment resolved, in `MOMENTS` order, with calm motion applied when `mods` asks for it.
pub fn resolve_with(s: &AppSettings, mods: Mods) -> Vec<(&'static str, Resolved)> {
    let mut all = resolve(s);
    if mods.calm {
        for (name, r) in all.iter_mut() {
            calm(name, r);
        }
    }
    if mods.off {
        for (_, r) in all.iter_mut() {
            r.on = false;
        }
    }
    all
}

/// Every moment resolved, in `MOMENTS` order.
pub fn resolve(s: &AppSettings) -> Vec<(&'static str, Resolved)> {
    let mut out: Vec<(&'static str, Resolved)> = Vec::with_capacity(MOMENTS.len());
    for m in MOMENTS {
        let parent = m
            .parent
            .and_then(|p| out.iter().find(|(n, _)| *n == p))
            .map(|(_, r)| r.clone())
            .unwrap_or(Resolved { on: true, pace: 1.0, curve: None, style: String::new() });
        let spec = spec_of(s, m);
        // content_motion is the content moment's switch when the file doesn't set it
        let usual_on = if m.name == "content" { parent.on && s.content_motion } else { parent.on };
        let curve = match spec.curve.as_deref() {
            Some("default") => None,
            Some(name) if BUILTIN_CURVES.iter().any(|(n, _)| *n == name) => Some(Curve::Named(name.to_string())),
            Some(name) => s.curves.get(name).map(|b| Curve::Bezier(*b)),
            None if m.curve => parent.curve.clone(),
            None => None,
        };
        out.push((
            m.name,
            Resolved {
                on: spec.on.unwrap_or(usual_on),
                pace: spec.pace.unwrap_or(parent.pace),
                curve,
                style: spec.style.unwrap_or_else(|| builtin_style(m, s)),
            },
        ));
    }
    out
}

/// How long `base_ms` of a moment's hand-timed piece lasts at the user's speed and the moment's
/// pace, the same as QML's `Motion.dur(name, base)`; None when it doesn't play (it, a parent or all
/// animation is off).
pub fn dur_ms(s: &AppSettings, mods: Mods, name: &str, base_ms: f64) -> Option<u64> {
    let all = resolve_with(s, mods);
    let (_, r) = all.iter().find(|(n, _)| *n == name)?;
    let speed = s.anim_scale();
    if !all[0].1.on || !r.on || speed <= 0.01 {
        return None;
    }
    Some((base_ms * speed * r.pace).round() as u64)
}

/// What the theme slice carries: the speed scale QML multiplies every length by (the speed setting
/// times `global`'s pace; 0 = no animation), and `moments` for `Motion`. A moment's `k` is its pace
/// relative to `global`'s (already in the scale); `strength` is a percent style as a factor.
pub fn slice(s: &AppSettings, mods: Mods) -> (f64, Value) {
    let all = resolve_with(s, mods);
    let global = &all[0].1;
    let scale = if global.on { s.anim_scale() * global.pace } else { 0.0 };
    let mut moments = Map::new();
    for (name, r) in &all {
        let curve = match &r.curve {
            None => Value::Null,
            Some(Curve::Named(n)) => json!(n),
            Some(Curve::Bezier(b)) => json!(b),
        };
        let strength = r
            .style
            .strip_suffix('%')
            .and_then(|n| n.parse::<f64>().ok())
            .map(|p| p / 100.0)
            .unwrap_or(1.0);
        moments.insert(
            name.to_string(),
            json!({
                "on": r.on,
                "k": r.pace / global.pace.max(PACE_MIN),
                "curve": curve,
                "style": r.style,
                "strength": strength,
            }),
        );
    }
    (scale, Value::Object(moments))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every QML file under qml/, with its path relative to the repository.
    fn qml_files() -> Vec<(String, String)> {
        fn walk(dir: &std::path::Path, out: &mut Vec<std::path::PathBuf>) {
            for e in std::fs::read_dir(dir).unwrap().flatten() {
                let p = e.path();
                if p.is_dir() {
                    walk(&p, out);
                } else if p.extension().map_or(false, |x| x == "qml") {
                    out.push(p);
                }
            }
        }
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let mut paths = Vec::new();
        walk(&root.join("qml"), &mut paths);
        // the example extensions too: they're what people copy
        walk(&root.join("extensions"), &mut paths);
        paths
            .into_iter()
            .map(|p| {
                let rel = p.strip_prefix(root).unwrap().to_string_lossy().replace('\\', "/");
                (rel, std::fs::read_to_string(&p).unwrap())
            })
            .collect()
    }

    /// Animation in QML goes through `Motion`, so the speed setting, "Off", the config file's
    /// lengths and each moment's pace and curve reach it: no length in plain numbers, no curve
    /// picked by hand (Easing.Linear excepted: clocks run at an even pace). A line that has a
    /// reason to differ says so with `// motion: fixed …`.
    #[test]
    fn qml_animations_go_through_motion() {
        let bare_ms = regex::Regex::new(r"(^|[{;]\s*)duration:\s*\d").unwrap();
        let bare_curve = regex::Regex::new(r"easing\.type:\s*Easing\.([A-Za-z]+)").unwrap();
        let mut found = Vec::new();
        for (path, text) in qml_files() {
            if path.ends_with("components/Motion.qml") {
                continue;
            }
            for (i, line) in text.lines().enumerate() {
                if line.contains("motion: fixed") {
                    continue;
                }
                let code = line.trim_start();
                if bare_ms.is_match(code) {
                    found.push(format!("{}:{}: a length in plain ms (use Motion.ms / a tier / Motion.dur): {}", path, i + 1, code));
                }
                for c in bare_curve.captures_iter(code) {
                    if &c[1] != "Linear" {
                        found.push(format!("{}:{}: Easing.{} picked by hand (use a Motion curve): {}", path, i + 1, &c[1], code));
                    }
                }
            }
        }
        assert!(found.is_empty(), "\n{}", found.join("\n"));
    }

    /// A list from the island (a slice, `ext.settings` before ExtContext copies it) reaches QML as
    /// Qt's own list type: it has `.length` and `[i]`, but `Array.isArray` says false, so a check
    /// with it quietly drops the list. The QML sims can't see this (their stand-in slices are plain
    /// JS), so it's caught here: read `.length` instead.
    #[test]
    fn qml_never_asks_array_isarray() {
        let mut found = Vec::new();
        for (path, text) in qml_files() {
            for (i, line) in text.lines().enumerate() {
                if line.contains("Array.isArray(") && !line.trim_start().starts_with("//") {
                    found.push(format!("{}:{}: {}", path, i + 1, line.trim()));
                }
            }
        }
        assert!(found.is_empty(), "\nArray.isArray is false for the island's lists; check `.length`:\n{}", found.join("\n"));
    }

    /// A moment QML asks for by name exists: a misspelled one quietly plays with the defaults and
    /// ignores the user's switch and the config file.
    #[test]
    fn qml_asks_only_for_moments_that_exist() {
        let call = regex::Regex::new(r#"Motion\.(enabled|dur|paced|pace|curve|curveSet|style|strength)\("([^"]+)""#).unwrap();
        let mut found = Vec::new();
        for (path, text) in qml_files() {
            for (i, line) in text.lines().enumerate() {
                for c in call.captures_iter(line) {
                    if !MOMENTS.iter().any(|m| m.name == &c[2]) {
                        found.push(format!("{}:{}: no moment called \"{}\"", path, i + 1, &c[2]));
                    }
                }
            }
        }
        assert!(found.is_empty(), "\n{}", found.join("\n"));
    }

    fn with(lines: &[(&str, &str)]) -> AppSettings {
        let mut s = AppSettings::default();
        for (k, v) in lines {
            s.animations.insert(k.to_string(), v.to_string());
        }
        s
    }

    fn get(s: &AppSettings, name: &str) -> Resolved {
        resolve(s).into_iter().find(|(n, _)| *n == name).unwrap().1
    }

    #[test]
    fn parents_come_first() {
        for (i, m) in MOMENTS.iter().enumerate() {
            if let Some(p) = m.parent {
                let pi = MOMENTS.iter().position(|x| x.name == p).expect(p);
                assert!(pi < i, "{} before its parent {}", m.name, p);
            } else {
                assert_eq!(i, 0, "only global is a root");
            }
        }
    }

    #[test]
    fn parses_hyprland_style_lines() {
        let bump = find("bump").unwrap();
        let none = |_: &str| false;
        assert_eq!(Spec::parse(bump, "off", &none).unwrap().to_line(), "off");
        assert_eq!(Spec::parse(bump, " on , 0.5 ", &none).unwrap().to_line(), "on, 0.5");
        assert_eq!(Spec::parse(bump, "yes, 2x, , 150", &none).unwrap().to_line(), "on, 2.0, , 150%");
        assert!(Spec::parse(bump, "on, 1, bounce", &none).is_err(), "bump is a spring");
        assert_eq!(Spec::parse(bump, "on, 1, default", &none).unwrap().curve.as_deref(), Some("default"));
        assert!(Spec::parse(bump, "maybe", &none).is_err());
        assert!(Spec::parse(bump, "on, 9", &none).is_err());
        assert!(Spec::parse(bump, "on, 1, , 400%", &none).is_err());
        assert!(Spec::parse(bump, "on, 1, , 1, extra", &none).is_err());

        let pages = find("pages").unwrap();
        assert_eq!(Spec::parse(pages, "on, , snappy, Fade", &|c| c == "snappy").unwrap().to_line(), "on, , snappy, fade");
        assert!(Spec::parse(pages, "on, , nope", &none).is_err());
        assert!(Spec::parse(pages, "on, , , sideways", &none).is_err());
        assert!(Spec::parse(find("shine").unwrap(), "on, 1, , big", &none).is_err());
    }

    #[test]
    fn children_inherit_what_they_leave_out() {
        let mut s = with(&[("island", "on, 1.5, bounce"), ("shine", "on, , default"), ("global", "on, 2")]);
        s.curves.insert("snappy".into(), [0.05, 0.9, 0.1, 1.05]);
        assert_eq!(get(&s, "morph").pace, 1.5);
        assert_eq!(get(&s, "morph").curve, Some(Curve::Named("bounce".into())));
        // "default" stops the parent's curve
        assert_eq!(get(&s, "shine").curve, None);
        // springs never take a curve, even one passed down
        assert_eq!(get(&s, "bump").curve, None);
        assert_eq!(get(&s, "pages").pace, 2.0);
        s.animations.insert("pages".into(), "on, , snappy".into());
        assert_eq!(get(&s, "pages").curve, Some(Curve::Bezier([0.05, 0.9, 0.1, 1.05])));
        // a curve the file no longer defines: the moment's own
        s.curves.clear();
        assert_eq!(get(&s, "pages").curve, None);
    }

    #[test]
    fn switches_follow_parents_and_settings() {
        let mut s = with(&[("island", "off"), ("shine", "on")]);
        assert!(!get(&s, "bump").on);
        assert!(get(&s, "shine").on, "a child's own on wins");
        assert!(get(&s, "pages").on);
        s.content_motion = false;
        assert!(!get(&s, "text").on && !get(&s, "notifications").on);
        s.animations.insert("text".into(), "on".into());
        assert!(get(&s, "text").on);
        s.springy = false;
        s.page_transition = 1;
        assert_eq!(get(&s, "island").style, "smooth");
        assert_eq!(get(&s, "pages").style, "fade");
        s.page_transition = 2;
        assert_eq!(get(&s, "pages").style, "stack");
        s.page_transition = 3;
        assert_eq!(get(&s, "pages").style, "zoom");
        // and a line can pick them too
        s.animations.insert("pages".into(), "on, , , zoom".into());
        s.page_transition = 0;
        assert_eq!(get(&s, "pages").style, "zoom");
        assert_eq!(get(&s, "bump").style, "100%");
    }

    #[test]
    fn slice_scales_by_global() {
        let s = with(&[("global", "on, 2"), ("bump", "on, 0.5, , 50%")]);
        let (scale, m) = slice(&s, Mods::default());
        assert_eq!(scale, 2.0);
        assert_eq!(m["bump"]["k"], json!(0.25));
        assert_eq!(m["bump"]["strength"], json!(0.5));
        assert_eq!(m["island"]["k"], json!(1.0));
        let (scale, _) = slice(&with(&[("global", "off")]), Mods::default());
        assert_eq!(scale, 0.0);
    }

    #[test]
    fn switching_keeps_the_rest_of_the_line() {
        let mut map = BTreeMap::new();
        map.insert("pages".to_string(), "on, 0.8, soft, fade".to_string());
        assert!(set_on(&mut map, "Pages", false));
        assert_eq!(map["pages"], "off, 0.8, soft, fade");
        assert!(set_on(&mut map, "bump", false));
        assert_eq!(map["bump"], "off");
        assert!(!set_on(&mut map, "nope", true));
        let curves = BTreeMap::new();
        assert!(set_line(&mut map, &curves, "bump", "on, 1, mine").is_err());
        assert!(set_line(&mut map, &curves, "bump", "").is_ok());
        assert!(!map.contains_key("bump"));
    }

    #[test]
    fn bezier_curves() {
        assert_eq!(parse_bezier("0.05, 0.9, 0.1, 1.05").unwrap(), [0.05, 0.9, 0.1, 1.05]);
        assert!(parse_bezier("0.05, 0.9, 0.1").is_err());
        assert!(parse_bezier("1.5, 0, 0, 1").is_err());
        assert!(parse_bezier("a, b, c, d").is_err());
        assert!(valid_curve_name("linear").is_err());
        assert!(valid_curve_name("my-curve_2").is_ok());
    }

    #[test]
    fn normalize_drops_what_it_cant_read() {
        let mut map = BTreeMap::new();
        map.insert("Bump".to_string(), "OFF".to_string());
        map.insert("nope".to_string(), "on".to_string());
        map.insert("pages".to_string(), "on, 99".to_string());
        normalize(&mut map);
        assert_eq!(map.len(), 1);
        assert_eq!(map["bump"], "off");
    }

    /// Rust's length of a moment matches QML's `Motion.dur`: the speed setting times the moment's
    /// pace (inherited from its parents), none when it's switched off anywhere up the tree.
    #[test]
    fn a_moments_length_follows_speed_pace_and_switches() {
        let s = AppSettings::default();
        assert_eq!(dur_ms(&s, Mods::default(), "lightshow", 9000.0), Some(9000));
        let s = with(&[("effects", "on, 2")]);
        assert_eq!(dur_ms(&s, Mods::default(), "lightshow", 9000.0), Some(18000), "the parent's pace passes down");
        let s = with(&[("effects", "on, 2"), ("lightshow", "on, 0.5")]);
        assert_eq!(dur_ms(&s, Mods::default(), "lightshow", 9000.0), Some(4500));
        let mut s = with(&[("global", "on, 2")]);
        s.anim_mode = 1; // fast: 0.65
        assert_eq!(dur_ms(&s, Mods::default(), "lightshow", 1000.0), Some(1300));
        assert_eq!(dur_ms(&with(&[("lightshow", "off")]), Mods::default(), "lightshow", 9000.0), None);
        assert_eq!(dur_ms(&with(&[("effects", "off")]), Mods::default(), "lightshow", 9000.0), None);
        assert_eq!(dur_ms(&with(&[("global", "off")]), Mods::default(), "lightshow", 9000.0), None);
        let mut s = AppSettings::default();
        s.anim_mode = 0; // speed: off
        assert_eq!(dur_ms(&s, Mods::default(), "lightshow", 9000.0), None);
        assert_eq!(dur_ms(&AppSettings::default(), Mods::default(), "nope", 9000.0), None);
    }

    /// Calm motion turns the bouncing, flashing and shaking moments off and the rest smooth, and
    /// never turns anything on; `off` stops it all.
    #[test]
    fn calm_motion_only_turns_things_down() {
        let calm = Mods { calm: true, off: false };
        let s = with(&[("pages", "on, 1, bounce, slide"), ("lightshow", "on")]);
        let all = resolve_with(&s, calm);
        let get = |n: &str| all.iter().find(|(m, _)| *m == n).unwrap().1.clone();
        assert!(!get("lightshow").on && !get("confetti").on && !get("bump").on && !get("shake").on);
        assert!(get("island").on && get("pages").on && get("text").on, "plain moves stay");
        assert_eq!(get("island").style, "smooth");
        assert_eq!(get("pages").style, "fade");
        assert_eq!(get("pages").curve, None, "a bouncing curve goes back to the moment's own");
        assert_eq!(dur_ms(&s, calm, "lightshow", 9000.0), None);
        // a moment switched off stays off
        let s = with(&[("text", "off")]);
        assert!(!resolve_with(&s, calm).iter().find(|(m, _)| *m == "text").unwrap().1.on);
        // off: no animation at all
        let (scale, _) = slice(&AppSettings::default(), Mods { calm: false, off: true });
        assert_eq!(scale, 0.0);
        let (scale, _) = slice(&AppSettings::default(), calm);
        assert!(scale > 0.0, "calm still moves");
    }
}
