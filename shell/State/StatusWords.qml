import QtQuick

// What deviates from normal, as the words the app bar shows: a choice the user made (muted, do not disturb) is neutral,
// a privacy matter or a real problem (microphone in use, screen shared, battery low, offline) takes the error colour and
// comes first, a warning (storage nearly full) after them. The bar decides how many of them it has room for and counts
// the rest in a "+N"; the sources feed the flags, this only orders and names.
QtObject {
    id: state

    property bool muted: false
    property bool doNotDisturb: false
    property bool microphoneInUse: false
    property bool screenShared: false
    property bool batteryLow: false
    property int batteryPercent: 0
    property bool offline: false
    // The free space is low (the notice of the system stands).
    property bool storageFull: false
    // Whether the notice of the system still stands: without it the storage word has nothing to open, and says why.
    property bool storageRemedy: false
    // The neutral word for a battery that is not low ("akku 64 %", Battery.note), or "".
    property string batteryNote: ""

    // Every word there can be, in the order they stand.
    readonly property var keys: ["microphone", "screen", "battery", "offline", "storage", "batteryNote", "muted", "doNotDisturb", "more"]
    // The deviations in order of weight: errors, then what the system tells, then choices; each names the place it opens,
    // a part of the controls panel or the bar's menu of the background apps.
    readonly property var deviations: [
        microphoneInUse ? word("microphone", "mikrofon an", "error", "sound", "ton") : null,
        screenShared ? word("screen", "bildschirm geteilt", "error", "background", "im hintergrund") : null,
        batteryLow ? word("battery", `akku ${batteryPercent} % · knapp`, "error", "battery", "akku") : null,
        offline ? word("offline", "offline", "error", "connections", "netz") : null,
        storageFull ? Object.assign(word("storage", "speicher", "warning", "storage", "belegung"), { reason: storageRemedy ? "" : "Die Meldung dazu ist geschlossen." }) : null,
        batteryNote !== "" ? word("batteryNote", batteryNote, "", "battery", "akku") : null,
        muted ? word("muted", "stumm", "", "sound", "ton") : null,
        doNotDisturb ? word("doNotDisturb", "nicht stören", "", "doNotDisturb", "nicht stören") : null
    ].filter(deviation => deviation !== null)

    // The word for the deviations a bar has no room for; it opens the controls at the top, and has the error square when
    // one of them is an error.
    function more(hidden: var): var {
        const text = `+${hidden.length}`;
        const status = ["error", "warning"].find(kind => hidden.some(deviation => deviation.status === kind)) ?? "";
        return word("more", text, status, "", "steuerung");
    }

    // `opens` names the place in the controls ("background" is the bar's own menu of the background apps), `place` what it is called; the name reads both.
    function word(key: string, text: string, status: string, opens: string, place: string): var {
        return { key, word: text, status, opens, name: `${text}, öffnet ${place}` };
    }
}
