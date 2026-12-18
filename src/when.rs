//! Dates and times written the way people type them, for the schedule: the launcher's
//! `schedule dentist tomorrow 3pm`, a to-do added as `pay rent friday`, a calendar entry `lunch 12:30`.
//!
//! Understood (English and Indonesian, any case):
//! - days: `today`, `tonight`, `tomorrow` / `tmr`, `day after tomorrow`, `monday` … (`mon`,
//!   `this friday`, `next friday`), `this weekend`, `next week`, `next month`, `next year`,
//!   `end of the month`; `hari ini`, `besok`, `lusa`, `nanti malam`, `senin` …, `akhir pekan`,
//!   `minggu depan`, `bulan depan`, `tahun depan`, `akhir bulan`
//! - from now: `in 3 days`, `in 2 hours`, `in 30 min`, `in an hour`, `in half an hour`, `in two
//!   weeks`, `in 2 months`, `in a year`, `in 2h`, `in 90m`; `3 hari lagi`, `sejam lagi`, `dalam
//!   setengah jam`
//! - dates: `25 dec`, `dec 25`, `25th of december`, `25 december 2027`, `25/12`, `25/12/2027`,
//!   `2027-12-25`, `25 desember`, the day of the month alone: `the 15th`, `on the 3rd`, `tanggal 15`
//! - times: `3pm`, `3:30 pm`, `15:00`, `15.30`, `at 9`, `jam 3 sore`, `pukul 07.00`, `noon`, `at noon`,
//!   `midnight`, `morning`, `evening`, `tonight at 8` (20:00), `pagi`, `siang`, `sore`, `malam`
//! - repeats: `every day` / `daily`, `weekdays`, `every monday`, `weekly`, `every other week` /
//!   `biweekly`, `every other friday`, `monthly`, `yearly`, `every morning` (daily at 9);
//!   `setiap hari`, `tiap senin`, `setiap pagi`
//!
//! `extract` finds such a phrase in a line and returns the rest as the title, so `dentist tomorrow
//! 3pm` is "dentist" tomorrow at 15:00. A time alone means the next time it comes (today, or
//! tomorrow once it's past); a weekday alone the next one (today counts while its time is ahead).

use chrono::{Datelike, Duration, NaiveDate, NaiveDateTime, NaiveTime, Weekday};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum Repeat {
    #[default]
    None,
    Daily,
    Weekdays,
    Weekly,
    /// every other week, on the first day's weekday
    Biweekly,
    Monthly,
    Yearly,
}

impl Repeat {
    pub fn as_str(self) -> &'static str {
        match self {
            Repeat::None => "",
            Repeat::Daily => "daily",
            Repeat::Weekdays => "weekdays",
            Repeat::Weekly => "weekly",
            Repeat::Biweekly => "biweekly",
            Repeat::Monthly => "monthly",
            Repeat::Yearly => "yearly",
        }
    }

    pub fn from_str(s: &str) -> Repeat {
        match s.trim().to_ascii_lowercase().as_str() {
            "daily" => Repeat::Daily,
            "weekdays" => Repeat::Weekdays,
            "weekly" => Repeat::Weekly,
            "biweekly" | "fortnightly" => Repeat::Biweekly,
            "monthly" => Repeat::Monthly,
            "yearly" => Repeat::Yearly,
            _ => Repeat::None,
        }
    }

    /// Whether an item first on `start` (with this repeat) happens on `day`.
    pub fn occurs_on(self, start: NaiveDate, day: NaiveDate) -> bool {
        if day < start {
            return false;
        }
        match self {
            Repeat::None => day == start,
            Repeat::Daily => true,
            Repeat::Weekdays => day.weekday().num_days_from_monday() < 5,
            Repeat::Weekly => day.weekday() == start.weekday(),
            Repeat::Biweekly => (day - start).num_days() % 14 == 0,
            // the 31st repeats on months that have one (like most calendars)
            Repeat::Monthly => day.day() == start.day(),
            Repeat::Yearly => day.day() == start.day() && day.month() == start.month(),
        }
    }

    /// The first day after `after` that an item first on `start` happens on (a repeating to-do
    /// ticked off moves there). None for no repeat.
    pub fn next_after(self, start: NaiveDate, after: NaiveDate) -> Option<NaiveDate> {
        if self == Repeat::None {
            return None;
        }
        let mut d = after.max(start - Duration::days(1)) + Duration::days(1);
        // (a year and a bit covers every repeat, the 29th of February's included)
        for _ in 0..(366 * 4 + 1) {
            if self.occurs_on(start, d) {
                return Some(d);
            }
            d += Duration::days(1);
        }
        None
    }
}

/// A moment read from text: a day, maybe a time, maybe a repeat.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct When {
    pub date: NaiveDate,
    pub time: Option<NaiveTime>,
    pub repeat: Repeat,
    /// the words named a day (not only a time or a repeat): a calendar entry typed on a chosen day
    /// keeps that day unless they did
    pub dated: bool,
}

impl When {
    pub fn at(&self) -> NaiveDateTime {
        self.date.and_time(self.time.unwrap_or(NaiveTime::MIN))
    }
}

// ---- words ---------------------------------------------------------------------------------------

fn weekday_of(w: &str) -> Option<Weekday> {
    Some(match w {
        "mon" | "monday" | "senin" => Weekday::Mon,
        "tue" | "tues" | "tuesday" | "selasa" => Weekday::Tue,
        "wed" | "wednesday" | "rabu" => Weekday::Wed,
        "thu" | "thur" | "thurs" | "thursday" | "kamis" => Weekday::Thu,
        "fri" | "friday" | "jumat" | "jum'at" => Weekday::Fri,
        "sat" | "saturday" | "sabtu" => Weekday::Sat,
        "sun" | "sunday" | "minggu" | "ahad" => Weekday::Sun,
        _ => return None,
    })
}

fn month_of(w: &str) -> Option<u32> {
    Some(match w {
        "jan" | "january" | "januari" => 1,
        "feb" | "february" | "februari" => 2,
        "mar" | "march" | "maret" => 3,
        "apr" | "april" => 4,
        "may" | "mei" => 5,
        "jun" | "june" | "juni" => 6,
        "jul" | "july" | "juli" => 7,
        "aug" | "august" | "agu" | "agt" | "agustus" => 8,
        "sep" | "sept" | "september" => 9,
        "oct" | "october" | "okt" | "oktober" => 10,
        "nov" | "november" => 11,
        "dec" | "december" | "des" | "desember" => 12,
        _ => return None,
    })
}

/// Words that only join a phrase to what's around it ("at 3", "on friday", "jam 3").
fn is_connector(w: &str) -> bool {
    matches!(w, "at" | "on" | "by" | "jam" | "pukul" | "pkl" | "tanggal" | "tgl")
}

/// A count written as a number or a word: `3`, `a`, `an`, `two`, `dua`, `couple` …
fn count_of(w: &str) -> Option<i64> {
    if let Ok(n) = w.parse::<i64>() {
        return Some(n);
    }
    Some(match w {
        "a" | "an" | "one" | "satu" => 1,
        "two" | "dua" | "couple" => 2,
        "three" | "tiga" | "few" => 3,
        "four" | "empat" => 4,
        "five" | "lima" => 5,
        "six" | "enam" => 6,
        "seven" | "tujuh" => 7,
        "eight" | "delapan" => 8,
        "nine" | "sembilan" => 9,
        "ten" | "sepuluh" => 10,
        "eleven" | "sebelas" => 11,
        "twelve" => 12,
        _ => return None,
    })
}

/// The day of the month in `15th`, `1st`, `22nd`, `3rd` (the suffix is needed: a bare number isn't one).
fn ordinal_day(w: &str) -> Option<u32> {
    let digits = w.strip_suffix("st").or_else(|| w.strip_suffix("nd")).or_else(|| w.strip_suffix("rd")).or_else(|| w.strip_suffix("th"))?;
    let d: u32 = digits.parse().ok()?;
    (1..=31).contains(&d).then_some(d)
}

/// The next time day `d` of a month comes (this month while it's still ahead, else the next; a
/// month without that day uses its last day).
fn next_day_of_month(d: u32, today: NaiveDate) -> NaiveDate {
    let in_month = |y: i32, m: u32| -> NaiveDate {
        let mut day = d;
        loop {
            if let Some(date) = NaiveDate::from_ymd_opt(y, m, day) {
                return date;
            }
            day -= 1;
        }
    };
    let this = in_month(today.year(), today.month());
    if this >= today {
        return this;
    }
    let (y, m) = if today.month() == 12 { (today.year() + 1, 1) } else { (today.year(), today.month() + 1) };
    in_month(y, m)
}

/// `months` months on from `date` (the 31st lands on a shorter month's last day).
fn add_months(date: NaiveDate, months: i32) -> NaiveDate {
    if months >= 0 {
        date.checked_add_months(chrono::Months::new(months as u32)).unwrap_or(date)
    } else {
        date.checked_sub_months(chrono::Months::new((-months) as u32)).unwrap_or(date)
    }
}

/// The coming weekend's Saturday (today on a weekend).
fn weekend(today: NaiveDate) -> NaiveDate {
    match today.weekday() {
        Weekday::Sat | Weekday::Sun => today,
        wd => today + Duration::days(5 - wd.num_days_from_monday() as i64),
    }
}

/// How far ahead: a length of time, or a number of months (a month isn't a fixed length).
#[derive(Clone, Copy, Debug, PartialEq)]
enum Amount {
    Time(Duration),
    Months(i32),
}

/// A part of the day, and the hour it means alone.
fn day_part(w: &str) -> Option<(u32, Part)> {
    Some(match w {
        "morning" | "pagi" => (9, Part::Am),
        "noon" | "siang" => (12, Part::Noon),
        "afternoon" | "sore" => (16, Part::Pm),
        "evening" => (19, Part::Pm),
        "night" | "malam" => (20, Part::Pm),
        _ => return None,
    })
}

#[derive(Clone, Copy, PartialEq)]
enum Part {
    Am,
    Noon,
    Pm,
}

/// `3pm`, `3:30pm`, `15:00`, `15.30`, `3`, `7am` → (hour, minute, am/pm given)
fn clock_of(w: &str) -> Option<(u32, u32, Option<bool>)> {
    let (core, pm) = if let Some(c) = w.strip_suffix("pm") {
        (c, Some(true))
    } else if let Some(c) = w.strip_suffix("am") {
        (c, Some(false))
    } else {
        (w, None)
    };
    let core = core.trim();
    if core.is_empty() {
        return None;
    }
    let (h, m) = match core.split_once([':', '.']) {
        Some((h, m)) if m.len() == 2 => (h.parse::<u32>().ok()?, m.parse::<u32>().ok()?),
        Some(_) => return None,
        None => (core.parse::<u32>().ok()?, 0),
    };
    if m > 59 {
        return None;
    }
    match pm {
        Some(_) if !(1..=12).contains(&h) => None,
        None if h > 23 => None,
        _ => Some((h, m, pm)),
    }
}

fn hm(h: u32, m: u32) -> Option<NaiveTime> {
    NaiveTime::from_hms_opt(h, m, 0)
}

/// `25/12`, `25/12/2027`, `2027-12-25` → (day, month, year)
fn numeric_date(w: &str) -> Option<(u32, u32, Option<i32>)> {
    if let Some((y, rest)) = w.split_once('-') {
        let (m, d) = rest.split_once('-')?;
        if y.len() != 4 {
            return None;
        }
        return Some((d.parse().ok()?, m.parse().ok()?, Some(y.parse().ok()?)));
    }
    let parts: Vec<&str> = w.split('/').collect();
    if parts.len() < 2 || parts.len() > 3 {
        return None;
    }
    let a: u32 = parts[0].parse().ok()?;
    let b: u32 = parts[1].parse().ok()?;
    let year = match parts.get(2) {
        Some(y) if y.len() == 4 => Some(y.parse().ok()?),
        Some(y) if y.len() == 2 => Some(2000 + y.parse::<i32>().ok()?),
        Some(_) => return None,
        None => None,
    };
    // day first (as written in most of the world), unless only month-first can be a date
    let (d, m) = if b > 12 && a <= 12 { (b, a) } else { (a, b) };
    Some((d, m, year))
}

// ---- reading a phrase ----------------------------------------------------------------------------

/// What one run of words said.
#[derive(Default)]
struct Found {
    date: Option<NaiveDate>,
    /// a weekday to land on (the next one)
    weekday: Option<(Weekday, bool)>,
    time: Option<NaiveTime>,
    /// a part of the day said without an hour ("tomorrow morning")
    part_hour: Option<u32>,
    /// "in 2 hours" from now
    offset: Option<Duration>,
    /// "next month", "in 2 months": months on from the day
    months: Option<i32>,
    /// the time was said without am / pm ("at 8"): "tonight at 8" moves it to the evening
    time_loose: bool,
    repeat: Repeat,
}

impl Found {
    /// Something of a moment was read already.
    fn any(&self) -> bool {
        self.date.is_some()
            || self.weekday.is_some()
            || self.time.is_some()
            || self.part_hour.is_some()
            || self.offset.is_some()
            || self.months.is_some()
            || self.repeat != Repeat::None
    }

    fn take_amount(&mut self, a: Amount) {
        match a {
            Amount::Time(d) => self.offset = Some(d),
            Amount::Months(m) => self.months = Some(m),
        }
    }
}

/// The word after `i` starts a piece of a phrase too.
fn followed_by_piece(words: &[String], i: usize, now: NaiveDateTime) -> bool {
    let mut probe = Found::default();
    i + 1 < words.len() && piece(words, i + 1, now, &mut probe) > 0
}

/// Tries to read words[i..] as one piece of a phrase; returns how many words it used.
fn piece(words: &[String], i: usize, now: NaiveDateTime, f: &mut Found) -> usize {
    let w = words[i].as_str();
    let next = |k: usize| words.get(i + k).map(String::as_str).unwrap_or("");
    let today = now.date();

    // repeats
    if matches!(w, "every" | "each" | "setiap" | "tiap") {
        let n = next(1);
        // "every other week", "every second friday", "every 2 weeks"
        if matches!(n, "other" | "second" | "2") {
            if matches!(next(2), "week" | "weeks" | "pekan" | "minggu") {
                f.repeat = Repeat::Biweekly;
                return 3;
            }
            if let Some(wd) = weekday_of(next(2)) {
                f.repeat = Repeat::Biweekly;
                f.weekday = Some((wd, false));
                return 3;
            }
            return 0;
        }
        let r = match n {
            "day" | "hari" => Some(Repeat::Daily),
            "weekday" | "weekdays" => Some(Repeat::Weekdays),
            "week" | "pekan" => Some(Repeat::Weekly),
            "month" | "bulan" => Some(Repeat::Monthly),
            "year" | "tahun" => Some(Repeat::Yearly),
            _ => None,
        };
        if let Some(r) = r {
            f.repeat = r;
            return 2;
        }
        if let Some(wd) = weekday_of(n) {
            f.repeat = Repeat::Weekly;
            f.weekday = Some((wd, false));
            return 2;
        }
        // "every morning", "setiap malam": every day at that part of it
        if let Some((h, _)) = day_part(n) {
            f.repeat = Repeat::Daily;
            if f.time.is_none() {
                f.part_hour = Some(h);
            }
            return 2;
        }
        return 0;
    }
    match w {
        "daily" | "everyday" => {
            f.repeat = Repeat::Daily;
            return 1;
        }
        "weekdays" => {
            f.repeat = Repeat::Weekdays;
            return 1;
        }
        "weekly" => {
            f.repeat = Repeat::Weekly;
            return 1;
        }
        "biweekly" | "fortnightly" => {
            f.repeat = Repeat::Biweekly;
            return 1;
        }
        "monthly" => {
            f.repeat = Repeat::Monthly;
            return 1;
        }
        "yearly" | "annually" => {
            f.repeat = Repeat::Yearly;
            return 1;
        }
        _ => {}
    }

    // days
    match w {
        "today" => {
            f.date = Some(today);
            return 1;
        }
        "tonight" => {
            f.date = Some(today);
            f.part_hour.get_or_insert(20);
            return 1;
        }
        "tomorrow" | "tmr" | "tmrw" | "besok" | "esok" => {
            f.date = Some(today + Duration::days(1));
            return 1;
        }
        "lusa" => {
            f.date = Some(today + Duration::days(2));
            return 1;
        }
        // "day after tomorrow", "the day after tomorrow"
        "day" if next(1) == "after" && next(2) == "tomorrow" => {
            f.date = Some(today + Duration::days(2));
            return 3;
        }
        "the" if next(1) == "day" && next(2) == "after" && next(3) == "tomorrow" => {
            f.date = Some(today + Duration::days(2));
            return 4;
        }
        "hari" if next(1) == "ini" => {
            f.date = Some(today);
            return 2;
        }
        "nanti" if next(1) == "malam" => {
            f.date = Some(today);
            f.part_hour.get_or_insert(20);
            return 2;
        }
        "weekend" | "wkend" => {
            f.date = Some(weekend(today));
            return 1;
        }
        "akhir" if next(1) == "pekan" => {
            f.date = Some(weekend(today));
            return 2;
        }
        "akhir" if next(1) == "bulan" => {
            f.date = Some(add_months(today.with_day(1).unwrap_or(today), 1) - Duration::days(1));
            return 2;
        }
        // "end of month", "end of the month"
        "end" if next(1) == "of" && (next(2) == "month" || (next(2) == "the" && next(3) == "month")) => {
            f.date = Some(add_months(today.with_day(1).unwrap_or(today), 1) - Duration::days(1));
            return if next(2) == "the" { 4 } else { 3 };
        }
        // "this friday", "this weekend", "this evening"
        "this" => {
            if let Some(wd) = weekday_of(next(1)) {
                f.weekday = Some((wd, false));
                return 2;
            }
            if matches!(next(1), "weekend" | "wkend") {
                f.date = Some(weekend(today));
                return 2;
            }
            if let Some((h, _)) = day_part(next(1)) {
                f.date = Some(today);
                if f.time.is_none() {
                    f.part_hour = Some(h);
                }
                return 2;
            }
            return 0;
        }
        "next" | "depan" if next(1) == "week" => {
            // next Monday
            let ahead = 7 - today.weekday().num_days_from_monday() as i64;
            f.date = Some(today + Duration::days(ahead));
            return 2;
        }
        "minggu" if next(1) == "depan" => {
            let ahead = 7 - today.weekday().num_days_from_monday() as i64;
            f.date = Some(today + Duration::days(ahead));
            return 2;
        }
        "next" if next(1) == "month" => {
            f.months = Some(1);
            return 2;
        }
        "next" if next(1) == "year" => {
            f.months = Some(12);
            return 2;
        }
        "bulan" if next(1) == "depan" => {
            f.months = Some(1);
            return 2;
        }
        "tahun" if next(1) == "depan" => {
            f.months = Some(12);
            return 2;
        }
        "next" => {
            if let Some(wd) = weekday_of(next(1)) {
                f.weekday = Some((wd, true));
                return 2;
            }
            return 0;
        }
        _ => {}
    }
    if let Some(wd) = weekday_of(w) {
        // A short name (`sun`, `sat`, `wed`) is a day only beside another part of the phrase
        // ("fri 3pm", "tomorrow … sat"): alone it's more likely a word ("buy sun cream").
        let short = w.len() <= 4 && !matches!(w, "rabu");
        if short && !f.any() && !followed_by_piece(words, i, now) {
            return 0;
        }
        // "minggu" alone is Sunday; "3 minggu lagi" is read below as weeks
        f.weekday = Some((wd, false));
        return 1;
    }

    // "in 3 days", "in an hour", "in half an hour", "in 2 months", "dalam setengah jam"
    if w == "in" || w == "dalam" {
        if let Some((a, used)) = amount(words, i + 1) {
            f.take_amount(a);
            return 1 + used;
        }
        return 0;
    }
    // "3 hari lagi", "sejam lagi", "2 bulan lagi"
    if let Some((a, used)) = amount(words, i) {
        if words.get(i + used).map(String::as_str) == Some("lagi") {
            f.take_amount(a);
            return used + 1;
        }
    }

    // the day of the month alone: "15th", "the 3rd" (and "on the 15th": "on" is a connector)
    if w == "the" {
        if let Some(d) = ordinal_day(next(1)) {
            // "the 25th of december" is a date, read on below from the day
            if month_of(next(2)).is_none() && !(next(2) == "of" && month_of(next(3)).is_some()) {
                f.date = Some(next_day_of_month(d, today));
                return 2;
            }
            let used = piece(words, i + 1, now, f);
            return if used > 0 { used + 1 } else { 0 };
        }
        return 0;
    }

    // dates: "25 dec [2027]", "dec 25 [2027]", "25th of december", "25/12", "2027-12-25"
    if let Some((d, m, y)) = numeric_date(w) {
        if let Some(date) = date_in_year(d, m, y, today) {
            f.date = Some(date);
            return 1;
        }
    }
    if let Some(m) = month_of(w) {
        if let Ok(d) = next(1).trim_end_matches([',', 's', 't', 'h', 'r', 'd']).parse::<u32>() {
            let year = next(2).parse::<i32>().ok().filter(|y| (2000..2200).contains(y));
            if let Some(date) = date_in_year(d, m, year, today) {
                f.date = Some(date);
                return if year.is_some() { 3 } else { 2 };
            }
        }
        return 0;
    }
    if let Ok(d) = w.trim_end_matches(['s', 't', 'h', 'n', 'd', 'r']).parse::<u32>() {
        // "25 dec", "25th of december"
        let of = usize::from(next(1) == "of");
        if let Some(m) = month_of(next(1 + of)) {
            let year = next(2 + of).parse::<i32>().ok().filter(|y| (2000..2200).contains(y));
            if let Some(date) = date_in_year(d, m, year, today) {
                f.date = Some(date);
                return if year.is_some() { 3 + of } else { 2 + of };
            }
        }
    }
    if let Some(d) = ordinal_day(w) {
        f.date = Some(next_day_of_month(d, today));
        return 1;
    }

    // times
    if matches!(w, "midnight" | "tengah") {
        if w == "tengah" && next(1) != "malam" {
            return 0;
        }
        f.time = hm(0, 0);
        return if w == "tengah" { 2 } else { 1 };
    }
    if let Some((h, part)) = day_part(w) {
        // only after another part of the phrase ("tomorrow morning", "3 sore"): alone it's a word
        // of the title ("makan malam")
        if !f.any() {
            return 0;
        }
        // "morning" etc. alone: its hour (a time said before it wins)
        if f.time.is_none() {
            f.part_hour = Some(h);
        } else if let Some(t) = f.time {
            f.time = shift_to_part(t, part);
            f.time_loose = false;
        }
        return 1;
    }
    if is_connector(w) {
        // "tanggal 15": the day of the month
        if matches!(w, "tanggal" | "tgl") {
            if let Ok(d) = next(1).parse::<u32>() {
                if (1..=31).contains(&d) && month_of(next(2)).is_none() {
                    f.date = Some(next_day_of_month(d, today));
                    return 2;
                }
            }
        }
        // "at noon", "at night": that part of the day's hour
        if let Some((h, _)) = day_part(next(1)) {
            if matches!(w, "at" | "jam" | "pukul") {
                f.time = hm(h, 0);
                return 2;
            }
        }
        // "at 3", "jam 3 sore", "pukul 07.00": a bare hour counts here
        if let Some((h, m, pm)) = clock_of(next(1)) {
            let mut used = 2;
            let mut t = resolve_clock(h, m, pm, true);
            let mut loose = pm.is_none();
            if pm.is_none() {
                if let Some((_, part)) = day_part(next(2)) {
                    t = t.and_then(|t| shift_to_part(t, part));
                    used = 3;
                    loose = false;
                } else if matches!(next(2), "am" | "pm") {
                    t = resolve_clock(h, m, Some(next(2) == "pm"), true);
                    used = 3;
                    loose = false;
                }
            }
            if let Some(t) = t {
                f.time = Some(t);
                f.time_loose = loose && !next(1).contains([':', '.']);
                return used;
            }
        }
        // "on friday", "at noon", "tanggal 25": the connector goes with what follows
        if followed_by_piece(words, i, now) {
            return 1;
        }
        return 0;
    }
    if let Some((h, m, pm)) = clock_of(w) {
        // a bare number isn't a time ("call mom 5"); "3pm", "15:00", "3 pm" are
        let has_mark = pm.is_some() || w.contains([':', '.']);
        if has_mark {
            if let Some(t) = resolve_clock(h, m, pm, false) {
                f.time = Some(t);
                return 1;
            }
        } else if matches!(next(1), "am" | "pm") {
            if let Some(t) = resolve_clock(h, m, Some(next(1) == "pm"), false) {
                f.time = Some(t);
                return 2;
            }
        }
    }
    0
}

/// A length of time ahead, and how many words it took: "3 days", "2 hours", "30 min", "an hour",
/// "half an hour", "an hour and a half", "a couple of days", "two weeks", "2 months", "a year",
/// "2h", "90m", "3d"; "2 jam", "3 hari", "setengah jam", "sejam", "sebulan".
fn amount(words: &[String], i: usize) -> Option<(Amount, usize)> {
    let w = words.get(i)?.as_str();
    let at = |k: usize| words.get(i + k).map(String::as_str).unwrap_or("");
    // one word: "sejam", "sehari", "seminggu", "sebulan", "setahun"; "2h", "90m", "3d", "2w"
    let one = match w {
        "sejam" => Some(Amount::Time(Duration::hours(1))),
        "sehari" => Some(Amount::Time(Duration::days(1))),
        "seminggu" | "sepekan" => Some(Amount::Time(Duration::weeks(1))),
        "sebulan" => Some(Amount::Months(1)),
        "setahun" => Some(Amount::Months(12)),
        _ => {
            let split = w.find(|c: char| !c.is_ascii_digit()).unwrap_or(w.len());
            let (num, unit) = w.split_at(split);
            match (num.parse::<i64>(), unit) {
                (Ok(n), "h" | "hr" | "hrs") if (1..=999).contains(&n) => Some(Amount::Time(Duration::hours(n))),
                (Ok(n), "m" | "min" | "mins") if (1..=9999).contains(&n) => Some(Amount::Time(Duration::minutes(n))),
                (Ok(n), "d") if (1..=999).contains(&n) => Some(Amount::Time(Duration::days(n))),
                (Ok(n), "w" | "wk" | "wks") if (1..=99).contains(&n) => Some(Amount::Time(Duration::weeks(n))),
                _ => None,
            }
        }
    };
    if let Some(a) = one {
        return Some((a, 1));
    }
    // "half an hour", "half hour", "setengah jam"
    if matches!(w, "half" | "setengah") {
        let skip = usize::from(matches!(at(1), "an" | "a"));
        if matches!(at(1 + skip), "hour" | "hr" | "jam") {
            return Some((Amount::Time(Duration::minutes(30)), 2 + skip));
        }
        return None;
    }
    let n = count_of(w)?;
    if !(1..=999).contains(&n) {
        return None;
    }
    // "a couple of days", "a few hours"
    let mut k = 1;
    if matches!(w, "a") && matches!(at(1), "couple" | "few") {
        k = 2;
    }
    let n = if k == 2 { count_of(at(1))? } else { n };
    if at(k) == "of" {
        k += 1;
    }
    let unit = at(k);
    let mut a = match unit {
        "min" | "mins" | "minute" | "minutes" | "menit" => Amount::Time(Duration::minutes(n)),
        "h" | "hr" | "hrs" | "hour" | "hours" | "jam" => Amount::Time(Duration::hours(n)),
        "day" | "days" | "hari" => Amount::Time(Duration::days(n)),
        "week" | "weeks" | "minggu" | "pekan" => Amount::Time(Duration::weeks(n)),
        "month" | "months" | "bulan" => Amount::Months(n as i32),
        "year" | "years" | "tahun" => Amount::Months(n as i32 * 12),
        _ => return None,
    };
    let mut used = k + 1;
    // "an hour and a half", "2 hours and a half"
    if at(used) == "and" && at(used + 1) == "a" && at(used + 2) == "half" {
        if let Amount::Time(d) = a {
            a = Amount::Time(d + d / (2 * n as i32));
            used += 3;
        }
    }
    Some((a, used))
}

/// A clock reading to a time. `loose`: said after "at" / "jam" without am/pm, where 1–7 most likely
/// means the afternoon ("at 3" = 15:00).
fn resolve_clock(h: u32, m: u32, pm: Option<bool>, loose: bool) -> Option<NaiveTime> {
    match pm {
        Some(true) => hm(if h == 12 { 12 } else { h + 12 }, m),
        Some(false) => hm(if h == 12 { 0 } else { h }, m),
        None if loose && (1..=7).contains(&h) => hm(h + 12, m),
        None => hm(h, m),
    }
}

/// "jam 3 sore" = 15:00, "jam 7 pagi" = 7:00, "jam 8 malam" = 20:00
fn shift_to_part(t: NaiveTime, part: Part) -> Option<NaiveTime> {
    use chrono::Timelike;
    let h = t.hour();
    let h12 = h % 12;
    match part {
        Part::Am => hm(h12, t.minute()),
        Part::Noon => hm(if h12 == 0 { 12 } else if h12 <= 5 { h12 + 12 } else { h12 }, t.minute()),
        Part::Pm => hm(h12 + 12, t.minute()),
    }
}

fn date_in_year(d: u32, m: u32, y: Option<i32>, today: NaiveDate) -> Option<NaiveDate> {
    match y {
        Some(y) => NaiveDate::from_ymd_opt(y, m, d),
        None => {
            let this = NaiveDate::from_ymd_opt(today.year(), m, d)?;
            // a date already past this year means next year's
            if this < today - Duration::days(1) {
                NaiveDate::from_ymd_opt(today.year() + 1, m, d)
            } else {
                Some(this)
            }
        }
    }
}

fn words_of(text: &str) -> Vec<String> {
    text.split_whitespace()
        .map(|w| w.trim_matches(|c: char| matches!(c, ',' | ';' | '!' | '?' | '(' | ')')).to_lowercase())
        .collect()
}

/// Turns what the words said into a moment.
fn settle(f: &Found, now: NaiveDateTime) -> Option<When> {
    let today = now.date();
    let mut time = f.time.or_else(|| f.part_hour.and_then(|h| hm(h, 0)));
    // "tonight at 8", "this evening at 9": an hour without am / pm is that evening's
    if let (true, Some(t), Some(ph)) = (f.time_loose, f.time, f.part_hour) {
        use chrono::Timelike;
        if ph >= 17 && t.hour() < 12 {
            time = hm(t.hour() + 12, t.minute());
        }
    }
    let mut date = f.date;
    // "next month", "in 2 months": from the day said, or today
    if let Some(m) = f.months {
        date = Some(add_months(date.unwrap_or(today), m));
    }
    if let Some(off) = f.offset {
        let at = now + off;
        date = Some(at.date());
        // "in 3 days" keeps no time; "in 2 hours" lands on one
        if off.num_hours() < 24 && off.num_days() == 0 && time.is_none() {
            use chrono::Timelike;
            time = hm(at.hour(), at.minute());
        }
    }
    if let Some((wd, next_week)) = f.weekday {
        if date.is_none() {
            let mut ahead = (wd.num_days_from_monday() as i64 - today.weekday().num_days_from_monday() as i64 + 7) % 7;
            if ahead == 0 {
                // today is that day: today while its time is ahead, else next week
                let still = time.map_or(true, |t| today.and_time(t) > now);
                if !still || next_week {
                    ahead = 7;
                }
            } else if next_week && ahead < 7 {
                // "next friday" said early in the week still means this coming one, like most apps
            }
            date = Some(today + Duration::days(ahead));
        }
    }
    let date = match (date, time) {
        (Some(d), _) => d,
        // a time alone: the next time it comes
        (None, Some(t)) => {
            if today.and_time(t) > now {
                today
            } else {
                today + Duration::days(1)
            }
        }
        // a repeat alone ("every day"): from today
        (None, None) if f.repeat != Repeat::None => today,
        (None, None) => return None,
    };
    let dated = f.date.is_some() || f.weekday.is_some() || f.offset.is_some() || f.months.is_some();
    Some(When { date, time, repeat: f.repeat, dated })
}

/// Reads a whole phrase ("tomorrow 3pm", "every monday 9:00") as a moment, or None when any word
/// of it isn't part of one.
pub fn parse(phrase: &str, now: NaiveDateTime) -> Option<When> {
    let words = words_of(phrase);
    if words.is_empty() {
        return None;
    }
    let mut f = Found::default();
    let mut i = 0;
    while i < words.len() {
        let used = piece(&words, i, now, &mut f);
        if used == 0 {
            return None;
        }
        i += used;
    }
    settle(&f, now)
}

/// Finds a date / time phrase in `text` and returns the rest (the title) with the moment it says.
/// The phrase is the longest run of words that reads as one; with several, the last (titles come
/// first: "call mom tomorrow 6pm"). None when there is no phrase, or nothing but the phrase.
pub fn extract(text: &str, now: NaiveDateTime) -> Option<(String, When)> {
    let raw: Vec<&str> = text.split_whitespace().collect();
    let words = words_of(text);
    let n = words.len();
    // runs of words that each read as part of a phrase
    let mut runs: Vec<(usize, usize, Found)> = Vec::new();
    let mut i = 0;
    while i < n {
        let mut f = Found::default();
        let start = i;
        let mut j = i;
        loop {
            if j >= n {
                break;
            }
            let used = piece(&words, j, now, &mut f);
            if used == 0 {
                break;
            }
            j += used;
        }
        if j > start {
            // a run that is only a connector ("at") isn't a phrase
            let only_connectors = words[start..j].iter().all(|w| is_connector(w));
            if !only_connectors {
                runs.push((start, j, f));
            }
            i = j;
        } else {
            i += 1;
        }
    }
    let (start, end, f) = runs.into_iter().last()?;
    let when = settle(&f, now)?;
    let title: Vec<&str> = raw[..start].iter().chain(raw[end..].iter()).copied().collect();
    let title = title.join(" ");
    let title = title.trim().trim_end_matches(|c: char| matches!(c, ',' | '-' | ':')).trim().to_string();
    if title.is_empty() {
        return None;
    }
    Some((title, when))
}

// ---- writing it back -----------------------------------------------------------------------------

const MONTHS: [&str; 12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

pub fn month_short(m: u32) -> &'static str {
    MONTHS[((m.max(1) - 1) % 12) as usize]
}

pub fn fmt_time(t: NaiveTime, clock24: bool) -> String {
    if clock24 {
        t.format("%H:%M").to_string()
    } else {
        t.format("%-I:%M %p").to_string()
    }
}

/// "Today", "Tomorrow", "Yesterday", "Fri", "Fri 12 Dec", "12 Dec 2027"
pub fn fmt_day(date: NaiveDate, today: NaiveDate) -> String {
    let diff = (date - today).num_days();
    match diff {
        0 => "Today".to_string(),
        1 => "Tomorrow".to_string(),
        -1 => "Yesterday".to_string(),
        2..=6 => date.format("%a").to_string(),
        _ if date.year() == today.year() => format!("{} {} {}", date.format("%a"), date.day(), month_short(date.month())),
        _ => format!("{} {} {}", date.day(), month_short(date.month()), date.year()),
    }
}

/// "Tomorrow 15:00", "Every Monday 9:00", "Fri 12 Dec"
pub fn describe(w: &When, today: NaiveDate, clock24: bool) -> String {
    let day = match w.repeat {
        Repeat::None => fmt_day(w.date, today),
        Repeat::Daily => "Every day".to_string(),
        Repeat::Weekdays => "Weekdays".to_string(),
        Repeat::Weekly => format!("Every {}", w.date.format("%A")),
        Repeat::Biweekly => format!("Every other {}", w.date.format("%A")),
        Repeat::Monthly => format!("Monthly on the {}", ordinal(w.date.day())),
        Repeat::Yearly => format!("Every {} {}", w.date.day(), month_short(w.date.month())),
    };
    match w.time {
        Some(t) => format!("{} {}", day, fmt_time(t, clock24)),
        None => day,
    }
}

pub fn ordinal(n: u32) -> String {
    let suf = match (n % 10, n % 100) {
        (_, 11..=13) => "th",
        (1, _) => "st",
        (2, _) => "nd",
        (3, _) => "rd",
        _ => "th",
    };
    format!("{}{}", n, suf)
}

#[cfg(test)]
mod tests {
    use super::*;

    // Sunday 6 Dec 2026, 22:32
    fn now() -> NaiveDateTime {
        NaiveDate::from_ymd_opt(2026, 12, 6).unwrap().and_hms_opt(22, 32, 0).unwrap()
    }
    fn d(m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(2026, m, day).unwrap()
    }
    fn t(h: u32, m: u32) -> Option<NaiveTime> {
        hm(h, m)
    }
    fn ex(s: &str) -> (String, NaiveDate, Option<NaiveTime>, Repeat) {
        let (title, w) = extract(s, now()).unwrap_or_else(|| panic!("no phrase in {:?}", s));
        (title, w.date, w.time, w.repeat)
    }

    #[test]
    fn days_and_times_in_english() {
        assert_eq!(ex("dentist tomorrow 3pm"), ("dentist".into(), d(12, 7), t(15, 0), Repeat::None));
        assert_eq!(ex("Call mom tomorrow at 6"), ("Call mom".into(), d(12, 7), t(18, 0), Repeat::None));
        assert_eq!(ex("standup at 9:30am"), ("standup".into(), d(12, 7), t(9, 30), Repeat::None));
        // a time already past today: tomorrow
        assert_eq!(ex("lunch 12:30"), ("lunch".into(), d(12, 7), t(12, 30), Repeat::None));
        // later today
        assert_eq!(ex("call 23:15"), ("call".into(), d(12, 6), t(23, 15), Repeat::None));
        assert_eq!(ex("pay rent friday"), ("pay rent".into(), d(12, 11), None, Repeat::None));
        assert_eq!(ex("review on next monday morning"), ("review".into(), d(12, 7), t(9, 0), Repeat::None));
        assert_eq!(ex("party 25 dec 8pm"), ("party".into(), d(12, 25), t(20, 0), Repeat::None));
        assert_eq!(ex("renew passport jan 5"), ("renew passport".into(), NaiveDate::from_ymd_opt(2027, 1, 5).unwrap(), None, Repeat::None));
        assert_eq!(ex("exam 2027-03-14 08:00"), ("exam".into(), NaiveDate::from_ymd_opt(2027, 3, 14).unwrap(), t(8, 0), Repeat::None));
        assert_eq!(ex("trip 12/24"), ("trip".into(), d(12, 24), None, Repeat::None));
        assert_eq!(ex("tomorrow 3pm dentist"), ("dentist".into(), d(12, 7), t(15, 0), Repeat::None));
        assert_eq!(ex("ping in 2 hours"), ("ping".into(), d(12, 7), t(0, 32), Repeat::None));
        assert_eq!(ex("check in 3 days"), ("check".into(), d(12, 9), None, Repeat::None));
        assert_eq!(ex("movie tonight"), ("movie".into(), d(12, 6), t(20, 0), Repeat::None));
    }

    #[test]
    fn indonesian() {
        assert_eq!(ex("rapat besok jam 3 sore"), ("rapat".into(), d(12, 7), t(15, 0), Repeat::None));
        assert_eq!(ex("olahraga besok jam 7 pagi"), ("olahraga".into(), d(12, 7), t(7, 0), Repeat::None));
        assert_eq!(ex("arisan lusa pukul 19.00"), ("arisan".into(), d(12, 8), t(19, 0), Repeat::None));
        assert_eq!(ex("bayar listrik jumat"), ("bayar listrik".into(), d(12, 11), None, Repeat::None));
        assert_eq!(ex("ulang tahun ibu 25 desember"), ("ulang tahun ibu".into(), d(12, 25), None, Repeat::None));
        assert_eq!(ex("makan malam nanti malam"), ("makan malam".into(), d(12, 6), t(20, 0), Repeat::None));
        assert_eq!(ex("kumpul 3 hari lagi"), ("kumpul".into(), d(12, 9), None, Repeat::None));
    }

    #[test]
    fn repeats() {
        assert_eq!(ex("gym every monday 7am"), ("gym".into(), d(12, 7), t(7, 0), Repeat::Weekly));
        assert_eq!(ex("vitamins daily 8:00"), ("vitamins".into(), d(12, 7), t(8, 0), Repeat::Daily));
        assert_eq!(ex("standup weekdays 9:30"), ("standup".into(), d(12, 7), t(9, 30), Repeat::Weekdays));
        assert_eq!(ex("ngaji setiap hari jam 5 sore"), ("ngaji".into(), d(12, 7), t(17, 0), Repeat::Daily));
        let start = d(12, 7); // a Monday
        assert!(Repeat::Weekly.occurs_on(start, d(12, 14)));
        assert!(!Repeat::Weekly.occurs_on(start, d(12, 15)));
        assert!(Repeat::Weekdays.occurs_on(start, d(12, 11)) && !Repeat::Weekdays.occurs_on(start, d(12, 12)));
        assert!(Repeat::Monthly.occurs_on(start, NaiveDate::from_ymd_opt(2027, 1, 7).unwrap()));
        assert!(!Repeat::Daily.occurs_on(start, d(12, 6)));
    }

    #[test]
    fn plain_text_is_left_alone() {
        assert!(extract("call mom 5", now()).is_none());
        assert!(extract("buy milk", now()).is_none());
        assert!(extract("excel 2016", now()).is_none());
        assert!(extract("buy sun cream", now()).is_none());
        assert!(extract("turn on lights", now()).is_none());
        assert_eq!(ex("brunch sat 10am"), ("brunch".into(), d(12, 12), t(10, 0), Repeat::None));
        assert_eq!(ex("makan malam besok"), ("makan malam".into(), d(12, 7), None, Repeat::None));
        assert!(extract("tomorrow", now()).is_none(), "nothing but the phrase: no title");
        assert_eq!(parse("tomorrow 3pm", now()).map(|w| (w.date, w.time)), Some((d(12, 7), t(15, 0))));
        assert!(parse("tomorrow lunch", now()).is_none());
    }

    #[test]
    fn smarter_phrases() {
        let y27 = |m: u32, day: u32| NaiveDate::from_ymd_opt(2027, m, day).unwrap();
        assert_eq!(ex("lunch tomorrow at noon"), ("lunch".into(), d(12, 7), t(12, 0), Repeat::None));
        assert_eq!(ex("call mom in an hour"), ("call mom".into(), d(12, 6), t(23, 32), Repeat::None));
        assert_eq!(ex("stretch in half an hour"), ("stretch".into(), d(12, 6), t(23, 2), Repeat::None));
        assert_eq!(ex("nap in an hour and a half"), ("nap".into(), d(12, 7), t(0, 2), Repeat::None));
        assert_eq!(ex("ping in 2h"), ("ping".into(), d(12, 7), t(0, 32), Repeat::None));
        assert_eq!(ex("dentist in two weeks"), ("dentist".into(), d(12, 20), None, Repeat::None));
        assert_eq!(ex("visit in a couple of days"), ("visit".into(), d(12, 8), None, Repeat::None));
        assert_eq!(ex("renew lease in 2 months"), ("renew lease".into(), y27(2, 6), None, Repeat::None));
        assert_eq!(ex("taxes next month"), ("taxes".into(), y27(1, 6), None, Repeat::None));
        assert_eq!(ex("checkup next year"), ("checkup".into(), y27(12, 6), None, Repeat::None));
        // a Sunday: this weekend is today
        assert_eq!(ex("party this weekend"), ("party".into(), d(12, 6), None, Repeat::None));
        assert_eq!(ex("pay rent on the 15th"), ("pay rent".into(), d(12, 15), None, Repeat::None));
        assert_eq!(ex("bills the 3rd"), ("bills".into(), y27(1, 3), None, Repeat::None), "past this month: next month's");
        assert_eq!(ex("gift 25th of december"), ("gift".into(), d(12, 25), None, Repeat::None));
        assert_eq!(ex("report end of the month"), ("report".into(), d(12, 31), None, Repeat::None));
        assert_eq!(ex("trip day after tomorrow"), ("trip".into(), d(12, 8), None, Repeat::None));
        assert_eq!(ex("movie tonight at 8"), ("movie".into(), d(12, 6), t(20, 0), Repeat::None));
        assert_eq!(ex("review this friday 3pm"), ("review".into(), d(12, 11), t(15, 0), Repeat::None));
        assert_eq!(ex("standup every other monday 9am"), ("standup".into(), d(12, 7), t(9, 0), Repeat::Biweekly));
        assert_eq!(ex("payroll biweekly"), ("payroll".into(), d(12, 6), None, Repeat::Biweekly));
        assert_eq!(ex("vitamins every morning"), ("vitamins".into(), d(12, 7), t(9, 0), Repeat::Daily));
    }

    #[test]
    fn smarter_indonesian() {
        let y27 = |m: u32, day: u32| NaiveDate::from_ymd_opt(2027, m, day).unwrap();
        assert_eq!(ex("bayar kos tanggal 15"), ("bayar kos".into(), d(12, 15), None, Repeat::None));
        assert_eq!(ex("rapat dalam setengah jam"), ("rapat".into(), d(12, 6), t(23, 2), Repeat::None));
        assert_eq!(ex("arisan bulan depan"), ("arisan".into(), y27(1, 6), None, Repeat::None));
        assert_eq!(ex("kumpul sejam lagi"), ("kumpul".into(), d(12, 6), t(23, 32), Repeat::None));
        assert_eq!(ex("laporan akhir bulan"), ("laporan".into(), d(12, 31), None, Repeat::None));
        assert_eq!(ex("ngaji setiap malam"), ("ngaji".into(), d(12, 7), t(20, 0), Repeat::Daily));
    }

    #[test]
    fn a_repeat_moves_on_to_its_next_day() {
        let mon = d(12, 7);
        assert_eq!(Repeat::Weekly.next_after(mon, mon), Some(d(12, 14)));
        assert_eq!(Repeat::Weekly.next_after(mon, d(12, 20)), Some(d(12, 21)), "overdue: the next one still to come");
        assert_eq!(Repeat::Biweekly.next_after(mon, mon), Some(d(12, 21)));
        assert_eq!(Repeat::Daily.next_after(mon, d(12, 9)), Some(d(12, 10)));
        assert_eq!(Repeat::Weekdays.next_after(d(12, 11), d(12, 11)), Some(d(12, 14)), "Friday: on to Monday");
        let jan31 = NaiveDate::from_ymd_opt(2027, 1, 31).unwrap();
        assert_eq!(Repeat::Monthly.next_after(jan31, jan31), NaiveDate::from_ymd_opt(2027, 3, 31));
        assert_eq!(Repeat::None.next_after(mon, mon), None);
    }

    #[test]
    fn written_back() {
        let today = d(12, 6);
        let w = When { date: d(12, 7), time: t(15, 0), repeat: Repeat::None, dated: true };
        assert_eq!(describe(&w, today, true), "Tomorrow 15:00");
        assert_eq!(describe(&w, today, false), "Tomorrow 3:00 PM");
        let w = When { date: d(12, 7), time: t(7, 0), repeat: Repeat::Weekly, dated: true };
        assert_eq!(describe(&w, today, true), "Every Monday 07:00");
        assert_eq!(fmt_day(d(12, 25), today), "Fri 25 Dec");
        assert_eq!(ordinal(22), "22nd");
    }
}
