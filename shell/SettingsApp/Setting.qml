import QtQuick
import Rekta

// One setting as a form lays it out (forms.md, "Fields"): the label above, the control below. What it is for is told by the
// stage while the pointer or the focus is on it, and by the control to a screen reader (StageWords).
Column {
    id: setting

    property string label
    // Its key in StageWords.
    property string about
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
}
