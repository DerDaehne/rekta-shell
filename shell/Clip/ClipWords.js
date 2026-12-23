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

// What follows the program's name under an entry: "vor 4 min · 3 zeilen".
function detail(time, lines) {
    return lines > 1 ? `${time} · ${lines} zeilen` : time;
}

function shortened(text) {
    const characters = Array.from(text);
    return characters.length > spokenLength ? `${characters.slice(0, spokenLength).join("")}…` : text;
}

function spoken(entry, time) {
    return [kindWord(entry.kind), shortened(entry.preview), entry.program, time, entry.lines > 1 ? `${entry.lines} zeilen` : "", entry.pinned ? "angeheftet" : ""].filter(part => part !== "").join(", ");
}

function removedWords(removals) {
    return removals.length === 1 ? "eintrag entfernt" : `${removals.length} einträge entfernt`;
}

// Its undo, and what follows its end: only then does the bin let go, as a pointer can hold the toast.
function removalToast(history, removals) {
    return {
        key: `clipboard-removal-${removals[0]}`,
        undo: () => [...removals].reverse().forEach(removal => history.undo(removal)),
        onEnd: reason => {
            if (reason !== "merged")
                removals.forEach(removal => history.forget(removal));
        }
    };
}

function undoPin(history, id) {
    return () => history.unpin(id);
}

function undoUnpin(history, id) {
    return () => history.pin(id);
}
