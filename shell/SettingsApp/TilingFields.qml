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
    property string problem

    readonly property var wideChoices: [
        {
            value: "left",
            text: "eins groß links"
        },
        {
            value: "columns",
            text: "alle nebeneinander"
        },
        {
            value: "free",
            text: "nicht kacheln"
        }
    ]
    readonly property var tallChoices: [
        {
            value: "top",
            text: "eins groß oben"
        },
        {
            value: "halves",
            text: "immer halbieren"
        },
        {
            value: "free",
            text: "nicht kacheln"
        }
    ]
    readonly property var gapChoices: [
        {
            value: "none",
            text: "kein"
        },
        {
            value: "narrow",
            text: "schmal"
        },
        {
            value: "wide",
            text: "breit"
        }
    ]
    readonly property var choices: TilingLayer.choicesOf(settings)
    readonly property var own: foundIn(facts.kwinrc)
    readonly property var option: foundIn(facts.option)
    // Where a value comes from that holds because nothing is chosen here: "kwinrc", "nix", or "" for the shell's.
    readonly property string layoutsFrom: choices.wide.chosen || choices.tall.chosen ? "" : own.layouts !== undefined ? "kwinrc" : option.layouts !== undefined ? "nix" : ""
    readonly property string gapFrom: choices.gap.chosen ? "" : own.gap ? "kwinrc" : option.gap ? "nix" : ""
    readonly property bool tiles: choices.tiling.value === "system" ? Kconfig.isTrue(own.enabled ?? option.enabled ?? "") : choices.tiling.value === "on"
    // Only then does the shortcut switch anything.
    readonly property bool tilesHere: facts.installed && facts.inRekta && tiles
    readonly property bool ownTiling: choices.tiling.value === "system" && own.enabled !== undefined
    readonly property bool hasOwnValues: own.enabled !== undefined || own.layouts !== undefined || own.gap || option.layouts !== undefined || option.gap
    readonly property bool chosenHere: Object.values(choices).some(choice => choice.chosen)
    readonly property string disabledReason: faultReason !== "" ? faultReason : facts.installed ? "" : "kacheln ist nicht installiert"

    function foundIn(kwinrc: string): var {
        return TilingLayer.foundIn((key, group) => Kconfig.valueIn(kwinrc, group, key));
    }

    function placeOf(from: string): string {
        return from === "kwinrc" ? "deiner kwinrc" : "deiner nix-konfiguration";
    }

    function wordOf(value: string): string {
        return [...wideChoices, ...tallChoices].find(choice => choice.value === value)?.text ?? "";
    }

    // What to know before the first choice: it ends the person's own line of arrangements for both formats at once.
    function ownLayoutsHint(): string {
        const press = !tilesHere || facts.shortcut === "" ? "" : ` oder drückst du ${facts.shortcut}`;
        const where = layoutsFrom === "kwinrc" ? " sie gelten in plasma und hier." : "";
        return `in ${placeOf(layoutsFrom)} stehen eigene anordnungen.${where} wählst du hier eine${press}, zählen sie in rekta nicht mehr, für beide formate. du kannst jederzeit zu ihnen zurück.`;
    }

    function unknownHint(): string {
        const line = layoutsFrom === "kwinrc" ? own.layouts : layoutsFrom === "nix" ? option.layouts : "";
        return TilingLayer.unknownLayouts(line).map(unknown => {
            const word = wordOf(TilingLayer.valueOf(unknown.instead) ?? "");
            return `„${unknown.name}“ kennt das kacheln nicht, ${word === "" ? "der eintrag zählt nicht" : `es gilt „${word}“`}.`;
        }).join(" ");
    }

    // What the shortcut switches between, per format of screen; a format whose windows float has nothing to switch.
    function switchedPairs(): string {
        const formats = [["breit", "tilingWide", choices.wide], ["hochkant", "tilingTall", choices.tall]];
        return formats.filter(([, key, choice]) => TilingLayer.otherOf(key, choice.value) !== "").map(([format, key]) => {
            const [first, second] = TilingLayer.pairOf(key).map(wordOf);
            return `${format} zwischen „${first}“ und „${second}“`;
        }).join(", ");
    }

    function shortcutHint(): string {
        const pairs = tilesHere ? switchedPairs() : "";
        if (pairs === "")
            return "";
        const change = "in den systemeinstellungen unter „kurzbefehle“, rekta-shell";
        if (facts.shortcut === "")
            return `für den wechsel der anordnung ist keine taste gesetzt. sie wechselt ${pairs}. du setzt sie ${change}.`;
        return `${facts.shortcut} wechselt auf dem bildschirm mit dem aktiven fenster die anordnung: ${pairs}. die taste änderst du ${change}.`;
    }

    // The default in words while the choice here differs from it; where values of the person's own lie below, those are
    // what comes back.
    function presetWord(key: string, options: var): string {
        if (hasOwnValues || !settings.differs(key))
            return "";
        return options.find(option => option.value === settings.preset(key))?.text ?? "";
    }

    function takeBack() {
        if (back.activeFocus)
            tilingToggle.forceActiveFocus();
        settings.forget(Object.keys(TilingLayer.values));
    }

    spacing: Tokens.spaceM

    Notice {
        objectName: "notInstalled"
        text: fields.facts.installed ? "" : "kacheln ist noch nicht installiert. nixos: setz programs.rekta-shell.tiling.enable auf true. fedora: führ rekta-update --tiling aus. melde dich danach neu an."
    }

    Notice {
        objectName: "notInRekta"
        text: fields.facts.inRekta ? "" : "du bist gerade nicht in rekta. was du hier wählst, gilt ab der nächsten rekta-sitzung."
    }

    Setting {
        width: parent.width
        hint: `fenster ordnen sich von selbst an, statt sich zu verdecken. ${fields.ownTiling ? "der wert kommt aus deiner kwinrc und gilt in plasma und hier. änderst du ihn hier, gilt das nur in rekta." : "was du hier wählst, gilt nur in rekta."}`
        problem: fields.problem

        Toggle {
            id: tilingToggle

            objectName: "tiling"
            width: parent.width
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
        hint: "wie sich fenster auf einem bildschirm anordnen, der breiter als hoch ist."
        choice: fields.choices.wide
        choices: fields.wideChoices
    }

    Arrangement {
        name: "tilingTall"
        label: "hochkanter bildschirm"
        hint: "wie sich fenster auf einem bildschirm anordnen, der höher als breit ist."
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
        hint: `zwischen den fenstern und am rand.${fields.gapFrom === "" ? "" : ` zurzeit gilt der abstand aus ${fields.placeOf(fields.gapFrom)}.`}`
        problem: fields.problem
        presetWord: fields.presetWord("tilingGap", fields.gapChoices)

        Segments {
            // None is chosen while a gap of the person's own holds.
            readonly property int shownIndex: fields.gapFrom !== "" ? -1 : fields.gapChoices.findIndex(option => option.value === fields.choices.gap.value)

            objectName: "tilingGap"
            width: parent.width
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

    Column {
        width: parent.width
        spacing: Tokens.spaceXs
        visible: fields.hasOwnValues && fields.chosenHere

        // First what the press takes back, then the button.
        SpokenHint {
            objectName: "wayBack"
            width: parent.width
            text: `„wieder eigene werte“ nimmt zurück, was du hier gewählt hast. dann gilt wieder, was in ${fields.placeOf(fields.own.enabled !== undefined || fields.own.layouts !== undefined || fields.own.gap ? "kwinrc" : "nix")} steht.`
        }

        Button {
            id: back

            objectName: "ownValues"
            text: "wieder eigene werte"
            disabledReason: fields.faultReason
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
        problem: fields.problem
        presetWord: fields.presetWord(name, choices)

        Select {
            objectName: arrangement.name
            width: parent.width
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
