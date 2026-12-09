import QtQml.WorkerScript

// JavaScript on a thread of its own, for work that would hold up the island if it ran in your
// page (sorting thousands of things, parsing a big file's text, a game's search). It's Qt's
// WorkerScript under a name that stays put: `source` is a .mjs file in your folder
// (`ext.url("worker.mjs")`), `sendMessage(obj)` sends it work, `onMessage` gets its answers.
// The worker file has no QML and no `ext`: plain JavaScript, `WorkerScript.onMessage = function(m)
// {…}` and `WorkerScript.sendMessage(answer)`. docs/extensions/performance.md
WorkerScript {}
