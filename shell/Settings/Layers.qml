import QtQml

// The settings in three layers, each one winning over the one before: the shell's own values, the defaults of the Nix
// configuration and the user's settings.json. The files come in and go out as text, so a host does the file work.
QtObject {
    id: layers

    // The Nix defaults as JSON, "" without them.
    property string defaultsText: ""
    // The user's settings.json, "" while it does not exist.
    property string userText: ""
    // The write gate: only the settings app opens it, the shell never does.
    property bool writable: false
    // Settings that may be written with the gate closed: the shell's own, as the side panel keeps its tiles' sizes.
    property list<string> writableKeys: []

    readonly property int version: 1
    // Every setting there is, with the value it has without any configuration.
    readonly property var builtIn: ({
            background: "solid",
            backgroundPicture: "",
            clipboardBudget: 33554432,
            clipboardEntries: 50,
            clipboardHistory: false,
            clipboardImage: 8388608,
            clipboardKeep: true,
            clipboardPinned: 20,
            clipboardText: 262144,
            contrast: "system",
            density: "auto",
            ground: "normal",
            panelWide: [],
            searchEscape: "close",
            seeThrough: "none",
            seeThroughStep: "slight",
            showRecent: true,
            skyAccent: "rose",
            sounds: true,
            theme: "system",
            tiling: "system",
            tilingGap: "none",
            tilingTall: "top",
            tilingWide: "left",
            transparency: "system"
        })
    readonly property var nixValues: parsed(defaultsText) ?? {}
    // null when the user's file holds no JSON object.
    readonly property var userContent: userText.trim() === "" ? {} : parsed(userText)
    // Why the user's file is not written: "broken" (it is read as empty), "newer" (a later version, read as it is),
    // or "" when it can be written.
    readonly property string fault: faultOf(userContent)
    readonly property var userValues: fault === "broken" ? {} : userContent
    // Why no value can be written, in a few words for a control that says so beside itself; "" when it can be.
    readonly property string faultWord: ({
            broken: "datei nicht lesbar",
            newer: "datei zu neu"
        })[fault] ?? ""
    // The accent the ground brings (colour.md:344–372): with the picture sky the one chosen for it, its default rose for a
    // name it does not bring, as the app shows it; ink with every other ground.
    readonly property string accent: value("background") !== "sky" ? "ink" : value("skyAccent") === "himmel" ? "himmel" : "rose"
    // The theme: dusk where chosen, else the system's; light and dark are Plasma's alone, so no file pins one.
    readonly property string theme: value("theme") === "dusk" ? "dusk" : "system"

    // The whole new settings.json, for the host to write before it returns; where that fails, it sets writeFailed.
    signal writeRequested(string text)
    property bool writeFailed: false

    function parsed(text: string): var {
        try {
            const content = JSON.parse(text);
            return typeof content === "object" && content !== null && !Array.isArray(content) ? content : null;
        } catch (error) {
            return null;
        }
    }

    function faultOf(content: var): string {
        if (content === null)
            return "broken";
        const fileVersion = content.version ?? version;
        if (!Number.isInteger(fileVersion) || fileVersion < 1)
            return "broken";
        return fileVersion > version ? "newer" : "";
    }

    // A value counts only for a setting there is and only in the type of that setting's own value, so a mistyped file
    // cannot reach the shell.
    function fits(key: string, candidate: var): bool {
        return builtIn.hasOwnProperty(key) && candidate !== undefined && typeof candidate === typeof builtIn[key] && Array.isArray(candidate) === Array.isArray(builtIn[key]);
    }

    // What a setting is without the user's file.
    function preset(key: string): var {
        return fits(key, nixValues[key]) ? nixValues[key] : builtIn[key];
    }

    function value(key: string): var {
        return fits(key, userValues[key]) ? userValues[key] : preset(key);
    }

    function differs(key: string): bool {
        return value(key) !== preset(key);
    }

    // Asks the host to write the user's file with the setting changed and every other key kept, also those this version
    // does not know. Refused behind a closed gate (for that key), over a file it cannot read as its own, and for a value that does not fit.
    // Returns whether the file holds the value now.
    function set(key: string, newValue: var): bool {
        return mayWrite(key) && fits(key, newValue) && change(next => next[key] = newValue);
    }

    // Takes the user's own values of these settings out of the file, so that what lies below them holds again.
    function forget(keys: var): bool {
        return keys.every(mayWrite) && change(next => keys.forEach(key => delete next[key]));
    }

    function mayWrite(key: string): bool {
        return (writable || writableKeys.includes(key)) && fault === "";
    }

    function change(edit: var): bool {
        // Through JSON, so that a "__proto__" key of the file stays data, where Object.assign would make it the prototype.
        const next = JSON.parse(JSON.stringify(userValues));
        next.version = version;
        edit(next);
        writeFailed = false;
        writeRequested(JSON.stringify(next, null, 2) + "\n");
        return !writeFailed;
    }

    function reportFault() {
        if (fault === "broken")
            console.warn("rekta-shell: settings.json holds no JSON object; the defaults apply and nothing writes over it");
    }

    onFaultChanged: reportFault()
    Component.onCompleted: reportFault()
}
