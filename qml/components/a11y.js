.pragma library
// Screen readers (Narrator, NVDA, JAWS): what a control is called when it has no words of its own.
// A switch, slider or menu in Settings is named after the row it sits in ("Calm motion"), so it
// isn't read out as a nameless "toggle button".

function rowOf(item) {
    var p = item ? item.parent : null
    for (var i = 0; i < 8 && p; ++i, p = p.parent) {
        if (typeof p.title === "string" && p.title.length > 0)
            return p
    }
    return null
}

// The title of the nearest row (or card) around `item`, or "".
function rowTitle(item) {
    var r = rowOf(item)
    return r ? r.title : ""
}

// What that row says: its value ("45%") and description, or "".
function rowDesc(item) {
    var r = rowOf(item)
    if (!r)
        return ""
    var v = typeof r.valueText === "string" && r.valueText.length > 0 ? r.valueText + ". " : ""
    return v + (typeof r.desc === "string" ? r.desc : "")
}
