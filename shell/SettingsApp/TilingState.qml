import QtQuick
import Rekta
import Settings

// Which arrangements, gap and switch hold, and where from: the choice made here, else the person's own kwinrc, else the
// Nix configuration's. The fields of the place "fenster" and the stage both read it.
QtObject {
    id: tilingState

    required property Layers settings
    // What the machine says about tiling (TilingFacts).
    required property var facts

    readonly property var wideChoices: choicesOf("tilingWide")
    readonly property var tallChoices: choicesOf("tilingTall")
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
    readonly property bool hasOwnValues: own.enabled !== undefined || own.layouts !== undefined || own.gap || option.layouts !== undefined || option.gap
    readonly property bool tiles: choices.tiling.value === "system" ? Kconfig.isTrue(own.enabled ?? option.enabled ?? "") : choices.tiling.value === "on"
    // Only then does the shortcut switch anything.
    readonly property bool tilesHere: facts.installed && facts.inRekta && tiles
    // What a wide and a tall screen show now: a value of the choices, or "" for an arrangement of the person's own that has
    // no word here.
    readonly property string wideNow: valueNow(choices.wide)
    readonly property string tallNow: valueNow(choices.tall)
    // The px of every gap, each key from where the session's KWin finds it: a choice wins over both files, a preset over none.
    readonly property var gapsNow: TilingLayer.gapsIn(choices.gap.chosen ? [] : [facts.kwinrc, facts.option].map(readerOf), TilingLayer.gapsOf(Tokens)[choices.gap.value] ?? 0)

    function choicesOf(key: string): var {
        return TilingLayer.values[key].map(value => ({ value, text: TilingLayer.words[value] }));
    }

    function readerOf(kwinrc: string): var {
        return (key, group) => Kconfig.valueIn(kwinrc, group, key);
    }

    function foundIn(kwinrc: string): var {
        return TilingLayer.foundIn(readerOf(kwinrc));
    }

    function valueNow(choice: var): string {
        if (!tiles)
            return "free";
        return layoutsFrom === "" ? choice.value : TilingLayer.generalValue((layoutsFrom === "kwinrc" ? own : option).layouts);
    }

    // The default in words while the choice here differs from it; where values of the person's own lie below, those are
    // what comes back.
    function presetOf(key: string, options: var): string {
        if (hasOwnValues || !settings.differs(key))
            return "";
        return options.find(option => option.value === settings.preset(key))?.text ?? "";
    }

    // The arrangement the shortcut switches this format to, in words, "" where its windows float.
    function otherOf(key: string): string {
        return wordOf(TilingLayer.otherOf(key, (key === "tilingWide" ? choices.wide : choices.tall).value));
    }

    // What the shortcut does next, "" where it does nothing; over arrangements of the person's own the fields say it.
    function shortcutSays(key: string): string {
        const other = otherOf(key);
        return tilesHere && facts.shortcut !== "" && layoutsFrom === "" && other !== "" ? ` ${facts.shortcut} wechselt zu „${other}“.` : "";
    }

    function wordOf(value: string): string {
        return TilingLayer.words[value] ?? "";
    }
}
