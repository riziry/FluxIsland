//! Fictional songs for screenshots and demos (`FLUX_DEMO_MEDIA=1`).

use super::*;

/// Demo media for screenshots: `FLUX_DEBUG=1` plus `FLUX_DEMO_MEDIA` set. Real sessions are never read
/// then, so nothing from the machine's own media (titles, tabs, artwork) can end up in a picture.
pub(crate) fn demo_media_enabled() -> bool {
    crate::app_info::debug_enabled() && std::env::var_os("FLUX_DEMO_MEDIA").is_some()
}

/// A made-up song: what the player reports, how its generated artwork looks, and its words.
struct DemoTrack {
    title: &'static str,
    artist: &'static str,
    duration: f64,
    /// where it is the first time it plays (the demo opens mid-song)
    start: f64,
    /// the artwork's sky, top left → bottom right
    sky: [(f32, f32, f32); 3],
    /// the glowing disc (sun or moon): centre and radius, in 0..1
    disc: (f32, f32, f32),
    lrc: &'static str,
}

const TRACKS: [DemoTrack; 2] = [
    DemoTrack {
        title: "Midnight Avenue",
        artist: "Neon Harbor",
        duration: 214.0,
        start: 63.0,
        sky: [(255.0, 146.0, 92.0), (222.0, 74.0, 150.0), (72.0, 58.0, 186.0)],
        disc: (0.62, 0.58, 0.24),
        lrc: MIDNIGHT_AVENUE,
    },
    DemoTrack {
        title: "Paper Planets",
        artist: "Lumen Lane",
        duration: 197.0,
        start: 0.0,
        sky: [(118.0, 226.0, 214.0), (56.0, 128.0, 226.0), (34.0, 30.0, 96.0)],
        disc: (0.34, 0.36, 0.17),
        lrc: PAPER_PLANETS,
    },
];

/// The words of a demo song (they stand in for LRCLIB, so the demo needs no network). Only in demo
/// mode: a real song with the same name still gets its real lyrics.
pub(crate) fn demo_lrc(title: &str, artist: &str) -> Option<&'static str> {
    if !demo_media_enabled() {
        return None;
    }
    TRACKS.iter().find(|t| t.title == title && t.artist == artist).map(|t| t.lrc)
}

/// The demo songs, one after another, with generated artwork. Next / previous / play-pause / seek
/// work on them like on a real player, and a song that runs out gives way to the next.
/// `FLUX_DEMO_MEDIA=none`: nothing playing at all. `FLUX_DEMO_MEDIA_PAUSE=<file>`: paused while that
/// file exists (to shoot what happens when the music stops).
pub(super) fn run_demo_media(sink: &EventSink, cmds: std::sync::mpsc::Receiver<MediaCmd>) {
    if std::env::var("FLUX_DEMO_MEDIA").map(|v| v.eq_ignore_ascii_case("none")).unwrap_or(false) {
        sink.send(AppEvent::MediaUpdated(MediaSnapshot::default()));
        loop {
            thread::sleep(Duration::from_secs(3600));
        }
    }
    let arts: Vec<(Option<Arc<BgraImage>>, Option<Arc<BgraImage>>, Color)> = TRACKS
        .iter()
        .map(|t| {
            let art = demo_artwork(t);
            let color = art.as_ref().map(|a| a.art_accent()).unwrap_or(Color::WHITE);
            let ambient = art.as_ref().map(|a| Arc::new(a.blurred(18)));
            (art.map(Arc::new), ambient, color)
        })
        .collect();
    let pause_marker = std::env::var_os("FLUX_DEMO_MEDIA_PAUSE").map(std::path::PathBuf::from);
    let mut idx = 0usize;
    let mut pos = TRACKS[0].start;
    let mut paused_by_user = false;
    let mut last = Instant::now();
    let mut send_at = Instant::now();
    loop {
        let mut changed = false;
        while let Ok(cmd) = cmds.try_recv() {
            match cmd {
                MediaCmd::Next => {
                    idx = (idx + 1) % TRACKS.len();
                    pos = 0.0;
                }
                MediaCmd::Prev => {
                    idx = (idx + TRACKS.len() - 1) % TRACKS.len();
                    pos = 0.0;
                }
                MediaCmd::PlayPause => paused_by_user = !paused_by_user,
                MediaCmd::SeekFrac(f) => pos = f.clamp(0.0, 1.0) * TRACKS[idx].duration,
                _ => {}
            }
            changed = true;
        }
        let now = Instant::now();
        let playing = !paused_by_user && !pause_marker.as_ref().is_some_and(|p| p.exists());
        if playing {
            pos += now.saturating_duration_since(last).as_secs_f64();
        }
        last = now;
        if pos >= TRACKS[idx].duration {
            idx = (idx + 1) % TRACKS.len();
            pos = 0.0;
            changed = true;
        }
        if changed || now >= send_at {
            let (t, (art, ambient, color)) = (&TRACKS[idx], &arts[idx]);
            sink.send(AppEvent::MediaUpdated(MediaSnapshot {
                has_session: true,
                session_count: 1,
                has_media: true,
                playing,
                title: t.title.to_string(),
                artist: t.artist.to_string(),
                source_name: "Spotify".to_string(),
                art: art.clone(),
                ambient_art: ambient.clone(),
                art_color: *color,
                duration_secs: t.duration,
                position_secs: pos,
                position_estimated: false,
                timeline_at: now,
            }));
            send_at = now + Duration::from_millis(500);
        }
        thread::sleep(Duration::from_millis(40));
    }
}

fn demo_artwork(t: &DemoTrack) -> Option<BgraImage> {
    let (w, h) = (220u32, 220u32);
    let mut rgba = vec![0u8; (w * h * 4) as usize];
    let stops = t.sky;
    let (sx, sy, sr) = t.disc;
    for y in 0..h {
        for x in 0..w {
            let fx = x as f32 / (w - 1) as f32;
            let fy = y as f32 / (h - 1) as f32;
            // a diagonal sky from the top left to the bottom right
            let k = (fx * 0.45 + fy * 0.55).clamp(0.0, 1.0);
            let (a, b, k) = if k < 0.5 { (stops[0], stops[1], k * 2.0) } else { (stops[1], stops[2], (k - 0.5) * 2.0) };
            let mut c = [a.0 + (b.0 - a.0) * k, a.1 + (b.1 - a.1) * k, a.2 + (b.2 - a.2) * k];
            // a soft glowing disc
            let (dx, dy) = (fx - sx, fy - sy);
            let glow = (1.0 - (dx * dx + dy * dy).sqrt() / sr).clamp(0.0, 1.0).powf(1.7) * 0.9;
            for ch in c.iter_mut() {
                *ch += (255.0 - *ch) * glow;
            }
            // dark hills along the bottom
            if fy > 0.72 + 0.06 * (fx * 7.0 + sx * 3.0).sin() {
                for ch in c.iter_mut() {
                    *ch *= 0.32;
                }
            }
            let i = ((y * w + x) * 4) as usize;
            rgba[i] = c[0].round().clamp(0.0, 255.0) as u8;
            rgba[i + 1] = c[1].round().clamp(0.0, 255.0) as u8;
            rgba[i + 2] = c[2].round().clamp(0.0, 255.0) as u8;
            rgba[i + 3] = 255;
        }
    }
    BgraImage::from_rgba8(w, h, &rgba)
}

// The demo songs' words (written for the demo; no real song's).
const MIDNIGHT_AVENUE: &str = "\
[00:12.00]Engines humming low and slow
[00:16.40]Every light is set to go
[00:20.80]We drive until the streets run out
[00:25.20]No more maps and no more doubt
[00:29.60]
[00:31.00]Midnight avenue, take me through
[00:35.40]Every sign is pointing you
[00:39.80]Windows down and radio on
[00:44.20]Singing till the night is gone
[00:48.60]
[00:50.00]Neon rivers on the glass
[00:54.40]Watching all the hours pass
[00:58.80]Hold the moment, hold it still
[01:03.20]Time can wait, and so it will
[01:07.60]Midnight avenue, midnight avenue
[01:12.00]All the city's shining through
[01:16.40]Every corner, every street
[01:20.80]Moving to a softer beat
[01:25.20]
[01:27.00]Say the word and we'll keep going
[01:31.40]Past the places no one's knowing
[01:35.80]Paper moon above the bay
[01:40.20]Chasing yesterday away
[01:44.60]Midnight avenue, take me home
[01:49.00]Never felt so far from alone
[01:53.40]Every heartbeat, every mile
[01:57.80]Keep it going for a while
[02:02.20]
[02:04.00]Lights are fading into blue
[02:08.40]Still the road leads back to you
[02:12.80]Midnight avenue, midnight avenue
[02:17.20]Nothing else I'd rather do
[02:21.60]Keep the engine running warm
[02:26.00]Ride it out into the storm
[02:30.40]Midnight avenue, take me through
[02:34.80]Every sign is pointing you
[02:39.20]
[02:41.00]Windows down and radio on
[02:45.40]Singing till the night is gone
[02:49.80]Midnight avenue
[02:54.20]
";

const PAPER_PLANETS: &str = "\
[00:06.50]Folding stars from yesterday
[00:10.80]Paper planets on display
[00:15.10]Every orbit that we drew
[00:19.40]Spinning slowly back to you
[00:23.70]
[00:25.00]Hang them up across the room
[00:29.30]Little worlds in quiet bloom
[00:33.60]If the night forgets our names
[00:37.90]We'll be dancing all the same
[00:42.20]Paper planets, paper skies
[00:46.50]Painted colors in your eyes
[00:50.80]Gravity is just a word
[00:55.10]Softest thing I've ever heard
[00:59.40]
[01:01.00]Draw a comet, let it fly
[01:05.30]Tape the moon a little high
[01:09.60]Every world we make by hand
[01:13.90]Lands exactly where we planned
[01:18.20]Paper planets, paper skies
[01:22.50]Painted colors in your eyes
[01:26.80]
";
