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
    // What a wide and a tall screen show now: a value of the choices, or "" for an arrangement of the person's own that has
    // no word here.
    readonly property string wideNow: valueNow(choices.wide)
    readonly property string tallNow: valueNow(choices.tall)
    // The px of every gap, each key from where the session's KWin finds it: a choice wins over both files, a preset over none.
    readonly property var gapsNow: TilingLayer.gapsIn(choices.gap.chosen ? [] : [facts.kwinrc, facts.option].map(readerOf), TilingLayer.gapsOf(Tokens)[choices.gap.value] ?? 0)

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

    function wordOf(value: string): string {
        return [...wideChoices, ...tallChoices].find(choice => choice.value === value)?.text ?? "";
    }
}
