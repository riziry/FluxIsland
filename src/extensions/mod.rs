//! Extensions on disk: what an extension is (its manifest), where they're found, what they keep,
//! the starter `--ext new` writes, and the watcher that reloads one being developed. What runs and
//! what the island shows of it is `features::extensions`; docs/extensions/ is the guide.
//!
//! | file        | what's in it                                                                |
//! |-------------|-----------------------------------------------------------------------------|
//! | manifest.rs | `extension.json`: its fields, checks, setting values                        |
//! | registry.rs | finding extensions (installed and development folders)                      |
//! | store.rs    | each extension's data file (`ext.store`)                                    |
//! | scaffold.rs | `--ext new`: a starter extension from the examples, or the full template    |
//! | sdk.rs      | `--ext sdk`: the Flux module as files, for an editor's QML language server  |
//! | watch.rs    | development folders: a change reloads that extension                        |
//! | cli.rs      | `--ext new / sdk / install / update / remove / list / path` from a terminal |
//! | helper.rs   | an extension's helper program (any language, JSON lines over stdin/stdout)  |
//! | install.rs  | install / update / remove from GitHub (a release's zip, or a branch)        |
//! | review.rs   | reading one before it's trusted: what its files show it can do              |

pub mod cli;
pub mod helper;
pub mod install;
pub mod manifest;
pub mod registry;
pub mod review;
pub mod scaffold;
pub mod sdk;
pub mod store;
pub mod watch;
