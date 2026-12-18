//! "What's new": the running version's notes from CHANGELOG.md (built into the exe), for Settings →
//! About and the note after an update (`AppController::maybe_whats_new`).

/// The changelog as it was when this build was made.
const CHANGELOG: &str = include_str!("../CHANGELOG.md");

/// One version's notes.
#[derive(Debug, PartialEq)]
pub struct Notes {
    pub version: String,
    /// "2026-12-12" ("" when the heading has none)
    pub date: String,
    /// its Markdown, links made absolute
    pub markdown: String,
}

/// The notes for `version` (its `## [x.y.z] - date` section), or None when the changelog has none.
pub fn notes_for(version: &str) -> Option<Notes> {
    notes_in(CHANGELOG, version, crate::app_info::REPO)
}

fn notes_in(changelog: &str, version: &str, repo: &str) -> Option<Notes> {
    let mut lines = changelog.lines();
    // find the heading
    let date = loop {
        let line = lines.next()?;
        let Some(rest) = line.strip_prefix("## [") else { continue };
        let Some((ver, tail)) = rest.split_once(']') else { continue };
        if ver.trim() == version {
            break tail.trim().trim_start_matches(['-', '–', ' ']).trim().to_string();
        }
    };
    // to the next version's heading (or a link list at the end)
    let mut body = Vec::new();
    for line in lines {
        if line.starts_with("## ") || (line.starts_with('[') && line.contains("]: http")) {
            break;
        }
        body.push(line);
    }
    let md = body.join("\n").trim().to_string();
    if md.is_empty() {
        return None;
    }
    Some(Notes { version: version.to_string(), date, markdown: absolute_links(&md, repo) })
}

/// Links into the repository ("docs/extensions/README.md") point at it on GitHub, where they open.
fn absolute_links(md: &str, repo: &str) -> String {
    if repo.is_empty() {
        return md.to_string();
    }
    let mut out = String::with_capacity(md.len() + 64);
    let mut rest = md;
    while let Some(i) = rest.find("](") {
        out.push_str(&rest[..i + 2]);
        rest = &rest[i + 2..];
        let target_end = rest.find(')').unwrap_or(rest.len());
        let target = &rest[..target_end];
        let low = target.to_ascii_lowercase();
        let outside = low.starts_with("http:") || low.starts_with("https:") || low.starts_with("mailto:") || low.starts_with('#');
        if !outside && !target.is_empty() {
            out.push_str(&format!("https://github.com/{}/blob/main/{}", repo, target.trim_start_matches("./")));
        } else {
            out.push_str(target);
        }
        rest = &rest[target_end..];
    }
    out.push_str(rest);
    out
}

/// Whether version `a` comes after `b` ("3.1.0" after "3.0.12"). Unreadable parts count as 0.
pub fn is_newer(a: &str, b: &str) -> bool {
    let parts = |v: &str| -> Vec<u64> {
        v.trim().trim_start_matches(['v', 'V']).split(['.', '-', '+']).take(3).map(|p| p.parse().unwrap_or(0)).collect()
    };
    let (pa, pb) = (parts(a), parts(b));
    for i in 0..3 {
        let (x, y) = (pa.get(i).copied().unwrap_or(0), pb.get(i).copied().unwrap_or(0));
        if x != y {
            return x > y;
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    const LOG: &str = "# Changelog\n\n## [Unreleased]\n\n- soon\n\n## [3.1.0] - 2026-12-20\n\n### Added\n\n- **Screens.** See the [guide](docs/user-guide.md#screens) or [the site](https://example.com).\n\n## [3.0.0] - 2026-12-12\n\n- older\n";

    #[test]
    fn a_versions_section_with_links_made_absolute() {
        let n = notes_in(LOG, "3.1.0", "owner/app").unwrap();
        assert_eq!(n.date, "2026-12-20");
        assert!(n.markdown.starts_with("### Added"));
        assert!(!n.markdown.contains("older") && !n.markdown.contains("soon"));
        assert!(n.markdown.contains("(https://github.com/owner/app/blob/main/docs/user-guide.md#screens)"));
        assert!(n.markdown.contains("(https://example.com)"), "links elsewhere stay as they are");
        assert_eq!(notes_in(LOG, "3.0.0", "owner/app").unwrap().markdown, "- older");
        assert!(notes_in(LOG, "9.9.9", "owner/app").is_none());
    }

    #[test]
    fn this_builds_changelog_has_its_version() {
        // releasing: Unreleased becomes the new version's section (docs/development.md)
        let v = crate::app_info::VERSION;
        assert!(notes_for(v).is_some(), "CHANGELOG.md has no section for {}", v);
    }

    #[test]
    fn versions_compare_by_number() {
        assert!(is_newer("3.1.0", "3.0.12"));
        assert!(is_newer("3.0.10", "3.0.9"));
        assert!(is_newer("v4.0.0", "3.9.9"));
        assert!(!is_newer("3.0.0", "3.0.0"));
        assert!(!is_newer("2.13.0", "3.0.0"));
    }
}
