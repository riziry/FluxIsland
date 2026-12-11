//! `--ext new <id> [page|float|game|helper|template]` (and Settings → Extensions → New): a working
//! extension to start from, copied from the examples in the repository (extensions/examples) or
//! the full template (extensions/template), under your id. Its callers add the `.qmlls.ini` for
//! editors (`sdk::set_up_folder`).

use super::manifest::{reserved_id, valid_id, FILE_NAME};
use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};

/// The kinds of starter: (kind, what it is, its files from the examples).
const STARTERS: &[(&str, &str, &[(&str, &str)])] = &[
    (
        "page",
        "a page with a setting and something it remembers",
        &[
            ("extension.json", include_str!("../../extensions/examples/hello-page/extension.json")),
            ("Page.qml", include_str!("../../extensions/examples/hello-page/Page.qml")),
        ],
    ),
    (
        "float",
        "a floating window that tucks into the screen's edge",
        &[
            ("extension.json", include_str!("../../extensions/examples/sticky-note/extension.json")),
            ("Note.qml", include_str!("../../extensions/examples/sticky-note/Note.qml")),
        ],
    ),
    (
        "game",
        "a game on the Games page, with a page of its own",
        &[
            ("extension.json", include_str!("../../extensions/examples/snake/extension.json")),
            ("Page.qml", include_str!("../../extensions/examples/snake/Page.qml")),
            ("Snake.qml", include_str!("../../extensions/examples/snake/Snake.qml")),
        ],
    ),
    (
        "helper",
        "a page with a helper program (Node) that does what QML can't",
        &[
            ("extension.json", include_str!("../../extensions/examples/repo-watch/extension.json")),
            ("Page.qml", include_str!("../../extensions/examples/repo-watch/Page.qml")),
            ("helper.js", include_str!("../../extensions/examples/repo-watch/helper.js")),
        ],
    ),
    (
        "template",
        "the full template: a page, a window and a game, a README, and a GitHub workflow that publishes releases",
        &[
            ("extension.json", include_str!("../../extensions/template/extension.json")),
            ("Page.qml", include_str!("../../extensions/template/Page.qml")),
            ("Window.qml", include_str!("../../extensions/template/Window.qml")),
            ("Game.qml", include_str!("../../extensions/template/Game.qml")),
            ("Prefs.qml", include_str!("../../extensions/template/Prefs.qml")),
            ("README.md", include_str!("../../extensions/template/README.md")),
            (".gitignore", include_str!("../../extensions/template/.gitignore")),
            (".github/workflows/release.yml", include_str!("../../extensions/template/.github/workflows/release.yml")),
        ],
    ),
];

/// Each kind with what it is (for `--ext new` without one).
pub fn described() -> Vec<(&'static str, &'static str)> {
    STARTERS.iter().map(|(k, d, _)| (*k, *d)).collect()
}

pub fn kinds() -> Vec<&'static str> {
    STARTERS.iter().map(|(k, _, _)| *k).collect()
}

/// `my-notes` → "My notes"
fn name_of(id: &str) -> String {
    let spaced = id.replace('-', " ");
    let mut cs = spaced.chars();
    match cs.next() {
        Some(c) => c.to_uppercase().chain(cs).collect(),
        None => String::new(),
    }
}

/// Writes a starter of `kind` as `<root>/<id>`. Its manifest gets your id and name, and its tiles
/// ids of their own (so it doesn't clash with the example it came from).
pub fn create(root: &Path, id: &str, kind: &str) -> Result<PathBuf, String> {
    if !valid_id(id) {
        return Err(format!("`{}` can't be an id: lower-case letters, digits and -, starting with a letter", id));
    }
    if reserved_id(id) {
        return Err(format!("`{}` is taken by the island itself: pick another name", id));
    }
    let Some((_, _, files)) = STARTERS.iter().find(|(k, _, _)| *k == kind) else {
        return Err(format!("no starter called `{}` (one of: {})", kind, kinds().join(", ")));
    };
    let dir = root.join(id);
    if dir.exists() {
        return Err(format!("{} is already there", dir.display()));
    }
    fs::create_dir_all(&dir).map_err(|e| format!("can't make {}: {}", dir.display(), e))?;
    for (name, text) in files.iter() {
        let out = if *name == FILE_NAME {
            let mut m: Value = serde_json::from_str(text).map_err(|e| e.to_string())?;
            m["id"] = Value::from(id);
            m["name"] = Value::from(name_of(id));
            m["version"] = Value::from("0.1.0");
            m["author"] = Value::from("");
            if let Some(tiles) = m.get_mut("tiles").and_then(|t| t.as_array_mut()) {
                for (i, t) in tiles.iter_mut().enumerate() {
                    t["id"] = Value::from(if i == 0 { id.to_string() } else { format!("{}-{}", id, i + 1) });
                    t["label"] = Value::from(name_of(id));
                }
            }
            if let Some(p) = m.get_mut("page").and_then(|p| p.as_object_mut()) {
                p.insert("label".into(), Value::from(name_of(id)));
            }
            serde_json::to_string_pretty(&m).map_err(|e| e.to_string())? + "\n"
        } else if *name == "README.md" {
            // its title: the new name
            match text.split_once('\n') {
                Some((first, rest)) if first.starts_with("# ") => format!("# {}\n{}", name_of(id), rest),
                _ => text.to_string(),
            }
        } else {
            text.to_string()
        };
        let path = dir.join(name.replace('/', "\\"));
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).map_err(|e| format!("can't make {}: {}", parent.display(), e))?;
        }
        fs::write(&path, out).map_err(|e| format!("can't write {}: {}", name, e))?;
    }
    Ok(dir)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::extensions::manifest::Manifest;

    #[test]
    fn every_starter_is_a_valid_extension_under_its_new_id() {
        let root = std::env::temp_dir().join(format!("flux-ext-scaffold-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        for kind in kinds() {
            let id = format!("my-{}", kind);
            let dir = create(&root, &id, kind).expect("written");
            let m = Manifest::read(&dir).unwrap_or_else(|p| panic!("{}: {:?}", kind, p));
            assert_eq!(m.id, id);
            assert_eq!(m.name, format!("My {}", kind));
            assert!(m.tiles.iter().all(|t| t.id.starts_with(&id)));
        }
        // the template's nested files, and its README under the new name
        let t = root.join("my-template");
        assert!(t.join(".github").join("workflows").join("release.yml").is_file());
        assert!(fs::read_to_string(t.join("README.md")).unwrap().starts_with("# My template\n"));
        assert!(create(&root, "my-page", "page").unwrap_err().contains("already there"));
        assert!(create(&root, "media", "page").unwrap_err().contains("taken"));
        assert!(create(&root, "x", "widget").unwrap_err().contains("no starter"));
        let _ = fs::remove_dir_all(&root);
    }
}
