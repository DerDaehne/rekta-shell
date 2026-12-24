import QtQuick
import Rekta

// What the display in the middle of the bar says after a key or a command of the shell: what the person has just set off
// and what is done with that. Volume, microphone, brightness, keyboard layout and the track a media key skips to are the
// current values of the system, which the shell's sources keep up to date; only a key shows the display, so a change by an
// app or a slider does not. Plasma's key services (kded6, powerdevil) act on the first of these keys; this only reads
// them. Everything else is a note, whole as it comes: the arrangement of the windows, "nicht stören", what was copied.
// What lasts, wants an answer, can be undone or came without the person is a toast, a banner or a status word instead.
// `news` is what a live region says: the value a key brought and every later change of the value shown, never the one from
// before the key, as Rekta sets the words with the new value (behaviour.md, `indicate()`).
QtObject {
    id: readout

    // Volumes as 1 for 100%; brightness in the units of powerdevil, against its maximum.
    property real volume: 0
    property bool muted: false
    property real micVolume: 0
    property bool micMuted: false
    // The most a volume key raises a volume to: 100%, or 150% where plasma-pa's settings allow more than 100%.
    property real volumeMax: 1
    property real brightness: 0
    property real brightnessMax: 0
    property string layoutName
    // The title of what the media keys act on, or its player's name; "" when there is nothing.
    property string track

    // volume | mic | brightness | layout | skip | note
    property string kind: "volume"
    // Which way the last media key skipped: next | previous.
    property string skipped: "next"
    // What a note says, as view() has it.
    property var note: null
    // The screen the info is about; null shows it on the primary one.
    property var screen: null
    readonly property real brightnessShare: brightnessMax > 0 ? Math.min(1, brightness / brightnessMax) : 0
    // { subject, word, icon, level, text, spoken }: what it is about, one of Rekta's icons, and level -1 where the text
    // stands in place of the meter. An info about the same subject changes in place, another one takes its place.
    readonly property var view: kind === "note" ? note : Object.assign({ subject: kind }, withSpoken(describe(kind)))
    readonly property string word: view.word
    readonly property string icon: view.icon
    readonly property real level: view.level
    readonly property string valueText: view.text
    readonly property string spoken: view.spoken
    // The words last given as news, or those that stood when a key came whose value is still to come.
    property string told

    signal pressed
    signal news(string words)

    // The kind each key shows, and which way it moves the volume.
    readonly property var kmixKeys: Object.assign(Object.create(null), {
            increase_volume: { kind: "volume", way: 1 },
            decrease_volume: { kind: "volume", way: -1 },
            increase_volume_small: { kind: "volume", way: 1 },
            decrease_volume_small: { kind: "volume", way: -1 },
            mute: { kind: "volume", way: 0 },
            mic_mute: { kind: "mic", way: 0 },
            increase_microphone_volume: { kind: "mic", way: 1 },
            decrease_microphone_volume: { kind: "mic", way: -1 }
        })

    // What a media key did, as its icon and word; "none" where the player could not do it.
    readonly property var mediaAnswers: ({
            play: { icon: "play", word: "wiedergabe" },
            pause: { icon: "pause", word: "pause" },
            stop: { icon: "stop", word: "stopp" },
            next: { icon: "next", word: "nächster titel" },
            previous: { icon: "previous", word: "voriger titel" },
            none: { icon: "music", word: "musik" }
        })

    function percent(fraction: real): string {
        return `${Math.round(fraction * 100)}%`;
    }

    // plasma-pa moves a volume to its target bounded by 0 and `volumeMax`, in whole percent, and mutes it exactly at 0:
    // a key that finds it already at the bound in its way changes nothing, and no new value comes back.
    function stays(fraction: real, isMuted: bool, way: int): bool {
        if (way > 0)
            return !isMuted && percent(fraction) === percent(volumeMax);
        if (way < 0)
            return isMuted && percent(fraction) === "0%";
        return false;
    }

    // Whether plasma-pa's settings (plasmaparc) let the volume keys raise a volume above 100%.
    function raisesAboveFull(plasmaparc: string): bool {
        let inGeneral = false;
        for (const rawLine of plasmaparc.split("\n")) {
            const line = rawLine.trim();
            if (line.startsWith("["))
                inGeneral = line === "[General]";
            else if (inGeneral && /^RaiseMaximumVolume(\[[^\]]*\])*=/.test(line))
                return /^(true|on|yes|1)$/i.test(line.slice(line.indexOf("=") + 1).trim());
        }
        return false;
    }

    // A volume at nothing, muted or not, shows its muted icon, as Rekta's own does (site.js:1168).
    function withIcon(view: var, icon: string): var {
        return Object.assign(view, { icon: view.level > 0 ? icon : `${icon}-muted` });
    }

    function withSpoken(view: var): var {
        return Object.assign({ spoken: `${view.word} ${view.text}` }, view);
    }

    // A text of its own is said apart from its word.
    function noteOf(subject: string, word: string, icon: string, text: string): var {
        return { subject, word, icon, level: -1, text, spoken: `${word}, ${text}` };
    }

    function describe(kind: string): var {
        switch (kind) {
        case "skip":
            return noteOf("media", mediaAnswers[skipped].word, mediaAnswers[skipped].icon, track);
        case "mic":
            return withIcon({ word: "mikrofon", level: micMuted ? 0 : Math.min(1, micVolume), text: micMuted ? "stumm" : percent(micVolume) }, "microphone");
        case "brightness":
            // ponytail: Rekta has no brightness icon; its "theme", a half-filled circle, stands in until Rekta answers the
            // report of that gap.
            return { word: "helligkeit", icon: "theme", level: brightnessShare, text: percent(brightnessShare) };
        case "layout":
            // ponytail: Rekta has no keyboard icon; its "edit", a pen, stands in until Rekta answers the report of that gap.
            return { word: "tastatur", icon: "edit", level: -1, text: layoutName };
        default:
            return withIcon({ word: "lautstärke", level: muted ? 0 : Math.min(1, volume), text: muted ? "stumm" : percent(volume) }, "speaker");
        }
    }

    // The volume and microphone keys reach the shell before kded6's new value comes back through PipeWire, so what
    // stands at the key is no news.
    function show(shownKind: string) {
        showOn(null, shownKind);
    }

    // The screen first, so that only its display takes the info.
    function showOn(shownScreen: var, shownKind: string) {
        unchanged.stop();
        screen = shownScreen;
        kind = shownKind;
        told = spoken;
        pressed();
    }

    // For a key whose value is already here: it came with the key, or the key cannot change it.
    function showWithNews(shownKind: string) {
        show(shownKind);
        tell();
    }

    function showNote(shownNote: var, shownScreen: var) {
        screen = shownScreen;
        note = shownNote;
        showOn(shownScreen, "note");
        tell();
    }

    function tell() {
        unchanged.stop();
        told = spoken;
        news(spoken);
    }

    // The parts change one after the other (the word and the value, a volume and its mute); only the whole is news.
    function tellChange() {
        if (spoken !== told)
            tell();
    }

    onSpokenChanged: Qt.callLater(tellChange)

    // A shortcut of kglobalaccel went off; the volume and microphone keys belong to its component "kmix".
    function shortcutPressed(component: string, action: string) {
        const key = kmixKeys[action];
        if (component !== "kmix" || !key)
            return;
        const atBound = key.kind === "mic" ? stays(micVolume, micMuted, key.way) : stays(volume, muted, key.way);
        if (atBound)
            showWithNews(key.kind);
        else
            show(key.kind);
    }

    // powerdevil tells every change of brightness; only a key's carries the context "brightness_key". The range is that of
    // the display it changed, so other changes and other displays leave what the readout shows alone.
    function brightnessReported(value: int, max: int, context: string) {
        if (context !== "brightness_key")
            return;
        brightnessMax = max;
        brightness = value;
        showWithNews("brightness");
    }

    // After the player was asked: `answer` is one of mediaAnswers. The title of the track a skip leads to comes later.
    function mediaPressed(answer: string) {
        if (track === "") {
            showNote(noteOf("media", mediaAnswers.none.word, mediaAnswers.none.icon, "es läuft nichts"), null);
        } else if (answer === "next" || answer === "previous") {
            skipped = answer;
            show("skip");
            unchanged.restart();
        } else {
            showNote(noteOf("media", mediaAnswers[answer].word, mediaAnswers[answer].icon, track), null);
        }
    }

    // A command set the volume or its mute; it says so at once where that changes nothing.
    function soundSet(changes: bool) {
        if (changes)
            show("volume");
        else
            showWithNews("volume");
    }

    function quietSet(on: bool) {
        showNote(noteOf("quiet", "meldungen", "bell", on ? "nicht stören an" : "nicht stören aus"), null);
    }

    function nothingUrgent() {
        showNote(noteOf("urgent", "meldungen", "bell", "nichts dringend"), null);
    }

    // That it was copied, never what.
    function copied() {
        showNote(noteOf("copy", "zwischenablage", "copy", "kopiert"), null);
    }

    // How windows tile on `shownScreen` now, or why the key changed nothing there.
    function arrangementTold(icon: string, text: string, shownScreen: var) {
        showNote(noteOf("arrangement", "anordnung", icon, text), shownScreen);
    }

    // A skip that leads to the same title, as back to the start of the track, brings no change to tell.
    readonly property Timer unchanged: Timer {
        interval: Tokens.durationLevel / 2
        onTriggered: readout.tell()
    }

    // With the new name: the handler that sees the switch runs before a binding to the name would have caught up.
    function layoutSwitched(name: string) {
        layoutName = name;
        showWithNews("layout");
    }
}
