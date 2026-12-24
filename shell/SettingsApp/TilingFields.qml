pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import Settings

// How windows tile in the rekta session: whether they do, their arrangement on a wide and on a tall screen, and the gap.
// Until the person chooses here, their own kwinrc holds, then the Nix configuration's; the fields name whichever does, and
// a choice can be taken back.
Column {
    id: fields

    required property Layers settings
    // What the machine says about tiling (TilingFacts): installed, kwinrc and option (the texts of the person's own kwinrc
    // and of the tiling option's, "" without one), shortcut (its key in words, "" for none) and inRekta.
    required property var facts
    // Why settings.json cannot be written, short and as a sentence; "" when it can be.
    property string faultReason
    // What the settings are for, in words; null without a stage.
    property StageWords words: null

    readonly property alias tilingState: tilingState
    readonly property var wideChoices: tilingState.wideChoices
    readonly property var tallChoices: tilingState.tallChoices
    readonly property var gapChoices: tilingState.gapChoices
    readonly property var choices: tilingState.choices
    readonly property string layoutsFrom: tilingState.layoutsFrom
    readonly property string gapFrom: tilingState.gapFrom
    readonly property bool tiles: tilingState.tiles
    // Only then does the shortcut switch anything.
    readonly property bool tilesHere: facts.installed && facts.inRekta && tiles
    readonly property bool ownTiling: choices.tiling.value === "system" && tilingState.own.enabled !== undefined
    readonly property bool hasOwnValues: tilingState.hasOwnValues
    readonly property bool chosenHere: Object.values(choices).some(choice => choice.chosen)
    readonly property string disabledReason: faultReason !== "" ? faultReason : facts.installed ? "" : TilingLayer.notInstalled

    function placeOf(from: string): string {
        return from === "kwinrc" ? "deiner kwinrc" : "deiner Nix-Konfiguration";
    }

    // What to know before the first choice: it ends the person's own line of arrangements for both formats at once.
    function ownLayoutsHint(): string {
        const press = !tilesHere || facts.shortcut === "" ? "" : ` oder drückst du ${facts.shortcut}`;
        const where = layoutsFrom === "kwinrc" ? " Sie gelten in Plasma und hier." : "";
        return `In ${placeOf(layoutsFrom)} stehen eigene Anordnungen.${where} Wählst du hier eine${press}, zählen sie in rekta nicht mehr, für beide Formate. Du kannst jederzeit zu ihnen zurück.`;
    }

    function unknownHint(): string {
        const line = layoutsFrom === "kwinrc" ? tilingState.own.layouts : layoutsFrom === "nix" ? tilingState.option.layouts : "";
        return TilingLayer.unknownLayouts(line).map(unknown => {
            const word = tilingState.wordOf(TilingLayer.valueOf(unknown.instead) ?? "");
            return `„${unknown.name}“ kennt das Kacheln nicht, ${word === "" ? "der Eintrag zählt nicht" : `es gilt „${word}“`}.`;
        }).join(" ");
    }

    // What the shortcut switches between; a format whose windows float has nothing to switch.
    function switchedPairs(): string {
        const formats = [["", "tilingWide", choices.wide], ["hochkant ", "tilingTall", choices.tall]];
        return formats.filter(([, key, choice]) => TilingLayer.otherOf(key, choice.value) !== "").map(([format, key]) => {
            const [first, second] = TilingLayer.pairOf(key).map(tilingState.wordOf);
            return `${format}zwischen „${first}“ und „${second}“`;
        }).join(", ");
    }

    function shortcutHint(): string {
        const pairs = tilesHere ? switchedPairs() : "";
        if (pairs === "")
            return "";
        const change = "in den Systemeinstellungen unter „Kurzbefehle“";
        if (facts.shortcut === "")
            return `Für den Wechsel zwischen den Anordnungen ist noch keine Taste gesetzt. Du setzt sie ${change}.`;
        return `${facts.shortcut} wechselt ${pairs}. Die Taste änderst du ${change}.`;
    }

    function spoken(key: string): string {
        return words?.spoken(key) ?? "";
    }

    function takeBack() {
        if (back.activeFocus)
            tilingToggle.forceActiveFocus();
        settings.forget(Object.keys(TilingLayer.values));
    }

    spacing: Tokens.spaceM

    TilingState {
        id: tilingState

        settings: fields.settings
        facts: fields.facts
    }

    Notice {
        objectName: "notInstalled"
        text: fields.facts.installed ? "" : "Das Kacheln ist noch nicht installiert. Auf NixOS setz programs.rekta-shell.tiling.enable auf true, auf Fedora führ rekta-update --tiling aus. Melde dich danach neu an."
    }

    Notice {
        objectName: "notInRekta"
        text: fields.facts.inRekta ? "" : "Du bist gerade nicht in rekta. Was du hier wählst, gilt ab der nächsten rekta-Sitzung."
    }

    Setting {
        width: parent.width
        about: "tiling"

        Toggle {
            id: tilingToggle

            objectName: "tiling"
            width: parent.width
            asRow: true
            description: fields.spoken("tiling")
            whyElsewhere: true
            disabledReason: fields.disabledReason
            label: "fenster kacheln"
            onWord: "an"
            offWord: "aus"
            checked: fields.tiles
            onToggled: {
                fields.settings.set("tiling", checked ? "on" : "off");
                checked = Qt.binding(() => fields.tiles);
            }
        }
    }

    Notice {
        objectName: "ownTiling"
        text: fields.ownTiling ? "Das kommt aus deiner kwinrc und gilt in Plasma und hier. Änderst du es hier, gilt das nur in rekta." : ""
    }

    Notice {
        objectName: "ownLayouts"
        text: fields.layoutsFrom === "" ? "" : fields.ownLayoutsHint()
    }

    Notice {
        objectName: "unknownLayouts"
        text: fields.unknownHint()
    }

    Arrangement {
        name: "tilingWide"
        label: "breiter bildschirm"
        choice: fields.choices.wide
        choices: fields.wideChoices
    }

    Arrangement {
        name: "tilingTall"
        label: "hochkanter bildschirm"
        choice: fields.choices.tall
        choices: fields.tallChoices
    }

    Notice {
        objectName: "shortcut"
        text: fields.shortcutHint()
    }

    Setting {
        width: parent.width
        label: "abstand"
        about: "tilingGap"

        Segments {
            // None is chosen while a gap of the person's own holds.
            readonly property int shownIndex: fields.gapFrom !== "" ? -1 : fields.gapChoices.findIndex(option => option.value === fields.choices.gap.value)

            objectName: "tilingGap"
            width: parent.width
            description: fields.spoken("tilingGap")
            whyElsewhere: true
            disabledReason: fields.disabledReason
            label: "abstand"
            options: fields.gapChoices.map(option => option.text)
            currentIndex: shownIndex
            onActivated: index => {
                fields.settings.set("tilingGap", fields.gapChoices[index].value);
                currentIndex = Qt.binding(() => shownIndex);
            }
        }
    }

    Notice {
        objectName: "ownGap"
        text: fields.gapFrom === "" ? "" : `Zurzeit gilt der Abstand aus ${fields.placeOf(fields.gapFrom)}.`
    }

    Column {
        width: parent.width
        spacing: Tokens.spaceXs
        visible: fields.hasOwnValues && fields.chosenHere

        // First what the press takes back, then the button.
        SpokenHint {
            objectName: "wayBack"
            width: parent.width
            text: `„wieder eigene werte“ nimmt zurück, was du hier gewählt hast. Dann gilt wieder, was in ${fields.placeOf(tilingState.own.enabled !== undefined || tilingState.own.layouts !== undefined || tilingState.own.gap ? "kwinrc" : "nix")} steht.`
        }

        Button {
            id: back

            objectName: "ownValues"
            text: "wieder eigene werte"
            disabledReason: fields.faultReason
            whyElsewhere: true
            onClicked: fields.takeBack()
        }
    }

    // A sentence that stands only while it has words.
    component Notice: SpokenHint {
        width: parent.width
        visible: text !== ""
    }

    // The arrangement for one format of screen. While arrangements of the person's own hold, a first option says so; it
    // goes with the first choice, and "wieder eigene werte" brings it back.
    component Arrangement: Setting {
        id: arrangement

        // The setting's key.
        required property string name
        required property var choice
        required property var choices
        readonly property var options: fields.layoutsFrom === "" ? choices : [
            {
                value: "",
                text: `aus ${fields.placeOf(fields.layoutsFrom)}`
            },
            ...choices]
        readonly property int shownIndex: fields.layoutsFrom !== "" ? 0 : choices.findIndex(option => option.value === choice.value)

        width: parent.width
        about: name

        Select {
            objectName: arrangement.name
            width: parent.width
            description: fields.spoken(arrangement.name)
            whyElsewhere: true
            disabledReason: fields.disabledReason
            label: arrangement.label
            options: arrangement.options
            currentIndex: arrangement.shownIndex
            onActivated: index => {
                fields.settings.set(arrangement.name, arrangement.options[index].value);
                currentIndex = Qt.binding(() => arrangement.shownIndex);
            }
        }
    }
}
