.pragma library

// What Rekta's sounds and the programs' own ask libcanberra for (Rekta: docs/sound.md).

// The value of a key of [Sounds] in a kdeglobals text, also with KConfig flags such as [$i]; "" without one.
function setting(ini, key) {
    let inSounds = false;
    for (const rawLine of ini.split("\n")) {
        const line = rawLine.trim();
        if (line.startsWith("["))
            inSounds = line === "[Sounds]";
        else if (inSounds && line.replace(/^(\w+)(\[[^\]]*\])*\s*=.*$/, "$1") === key && line.includes("="))
            return line.slice(line.indexOf("=") + 1).trim();
    }
    return "";
}

// The sound theme of the person's kdeglobals; the rekta session's default is its own (session/kdeglobals).
function theme(ini) {
    return setting(ini, "Theme") || "rekta";
}

// Plasma's "enable notification sounds".
function enabled(ini) {
    return !["false", "off", "no", "0"].includes(setting(ini, "Enable").toLowerCase());
}

// How loud an event is in the situations that hold, as a share of its level: the smallest of its row that applies.
function factor(row, situations) {
    return Math.min(...Object.keys(row).filter(name => name === "calm" || situations[name]).map(name => row[name]));
}

// The name in a sound theme each event of Rekta plays by; a theme of someone else's answers it with its own.
const names = {
    "notification": "message-new-instant",
    "critical": "message-attention",
    "refusal": "dialog-error",
    "volume": "audio-volume-change"
};

// Quieter is a sound of its own: canberra-gtk-play's --volume would lower the person's notification channel for good. A
// theme without one answers with the name before "-quiet", at its full level.
function quieter(name, share) {
    return share < 1 ? `${name}-quiet` : name;
}

function figure(event, share) {
    return quieter(names[event], share);
}

// How long an event's figure sounds, in ms.
function lengthOf(recipe, event) {
    return Math.max(...recipe.figures[event].notes.map(note => note[0])) + recipe.decay;
}

// The sound a notification brings, as [name, file], or [] without one. A file has no quieter form.
function own(hints, share) {
    const name = String(hints["sound-name"] ?? "");
    const file = String(hints["sound-file"] ?? "");
    return name || file ? [name && quieter(name, share), file] : [];
}

// The KDE event a notification tells, as [program, event], or [] for any other. The program is part of a file's name.
function kdeEvent(hints) {
    const program = String(hints["x-kde-appname"] ?? "");
    const event = String(hints["x-kde-eventId"] ?? "");
    return event && /^[A-Za-z0-9_][A-Za-z0-9._ -]*$/.test(program) ? [program, event] : [];
}
