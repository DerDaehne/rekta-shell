.pragma library

// The words of the clipboard history, and what a change offers to take back. A library outlives the surface, so an undo
// handed to the shell's toaster still works once the surface has gone.

const kinds = {
    text: "text",
    html: "text",
    files: "dateien",
    image: "bild"
};
// The most of an entry a screen reader hears: enough to tell it from others, never a long text whole.
const spokenLength = 60;

function kindWord(kind) {
    return kinds[kind] ?? "eintrag";
}

// The line under an entry: "Konsole · vor 4 min · 3 zeilen".
function detail(program, time, lines) {
    return [program, time, lines > 1 ? `${lines} zeilen` : ""].filter(part => part !== "").join(" · ");
}

function shortened(text) {
    const characters = Array.from(text);
    return characters.length > spokenLength ? `${characters.slice(0, spokenLength).join("")}…` : text;
}

function spoken(entry, time) {
    return [kindWord(entry.kind), shortened(entry.preview), entry.program, time, entry.lines > 1 ? `${entry.lines} zeilen` : "", entry.pinned ? "angeheftet" : ""].filter(part => part !== "").join(", ");
}

function undoRemoval(history) {
    return () => history.undo();
}

function undoPin(history, id) {
    return () => history.unpin(id);
}

function undoUnpin(history, id) {
    return () => history.pin(id);
}
