import QtQuick
import Rekta

// One setting as a form lays it out (forms.md, "Fields"): the label above, the control, and below it a hint. The hint
// names the Nix default once the user's value differs from it.
Column {
    id: setting

    property string label
    property string hint
    // The default in words, set while the user's value differs from it.
    property string presetWord
    // Why the field cannot be changed, as a sentence with its remedy; it stands in place of the hint.
    property string problem
    default property alias control: holder.data

    spacing: Tokens.spaceXs

    FieldLabel {
        objectName: "label"
        visible: setting.label !== ""
        text: setting.label
    }

    Item {
        id: holder

        width: setting.width
        height: children.length > 0 ? children[0].height : 0
    }

    SpokenHint {
        objectName: "hint"
        width: setting.width
        text: setting.problem !== "" ? setting.problem : setting.presetWord === "" ? setting.hint : `${setting.hint} vorgabe: ${setting.presetWord}.`
    }
}
