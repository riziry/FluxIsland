//! Extensions on disk: what an extension is (its manifest), where they're found, what they keep,
//! the starter `--ext new` writes, and the watcher that reloads one being developed. What runs and
//! what the island shows of it is `features::extensions`; docs/extensions.md is the guide.
//!
//! | file        | what's in it                                                                |
//! |-------------|-----------------------------------------------------------------------------|
//! | manifest.rs | `extension.json`: its fields, checks, setting values                        |
//! | registry.rs | finding extensions (installed and development folders)                      |
//! | store.rs    | each extension's data file (`ext.store`)                                    |
//! | scaffold.rs | `--ext new`: a starter extension from the examples                          |
//! | watch.rs    | development folders: a change reloads that extension                        |
//! | cli.rs      | `--ext new / list / path` from a terminal                                   |

pub mod cli;
pub mod manifest;
pub mod registry;
pub mod scaffold;
pub mod store;
pub mod watch;
