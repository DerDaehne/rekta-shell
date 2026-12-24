pragma ComponentBehavior: Bound

import QtQuick

// The middle of the app bar (navigation.md, "The middle of the bar"; rekta.css:1005–1013): a product's own short line,
// xs in the secondary colour. Rekta gives it no controls; here a press on it signals `tapped`. Several parts stand
// side by side, space-s apart on one baseline, and the last is cut with an ellipsis. The bar gives it the room the
// controls leave; pinned it keeps its words up to half the bar and the controls make room instead.
Item {
    id: middle

    property list<string> parts
    // Feedback said nowhere else that lasts a moment, such as a key waiting for its second key.
    property bool pinned: false
    // The part set in tabular figures, such as a time; -1 for none.
    property int figuresPart: -1
    // What the line is about, such as "window" or "music"; a change fades the new line in (motion.md, "State changes").
    property string kind
    signal tapped
    readonly property bool present: parts.length > 0
    property real shown: 1
    // Where the last part ends, taken from the texts: a FontMetrics measures a regular word 1 to 3 px short of what a
    // Text draws, and the last part is then cut.
    property real textEnd: 0
    property int built: 0

    implicitWidth: present ? textEnd : 0
    implicitHeight: metrics.height
    clip: true
    Accessible.role: Accessible.StaticText
    Accessible.name: parts.join(" ")

    onKindChanged: arrive.restart()

    FontMetrics {
        id: metrics

        font.family: Tokens.fontSans
        font.features: Typeface.features
        font.pixelSize: Tokens.fontSizeXs
    }

    TapHandler {
        // A slow click is still a click.
        longPressThreshold: 0

        onTapped: middle.tapped()
    }

    NumberAnimation {
        id: arrive
        objectName: "arrive"

        target: middle
        property: "shown"
        from: 0
        to: 1
        duration: Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeBase
    }

    Repeater {
        id: texts

        model: middle.parts

        onItemAdded: middle.built++
        onItemRemoved: middle.built++

        delegate: Text {
            id: part

            required property string modelData
            required property int index
            readonly property bool last: index === middle.parts.length - 1
            // itemAt does not notify; `built` counts the delegates that came and went.
            readonly property Item before: middle.built >= 0 && index > 0 ? texts.itemAt(index - 1) : null

            objectName: `part ${index}`
            x: before ? before.x + before.implicitWidth + Tokens.spaceS : 0
            anchors.verticalCenter: parent.verticalCenter
            width: last ? Math.max(0, middle.width - x) : implicitWidth
            text: modelData
            textFormat: Text.PlainText
            elide: last ? Text.ElideRight : Text.ElideNone
            font.family: Tokens.fontSans
            font.features: index === middle.figuresPart ? Typeface.tabular : Typeface.features
            font.pixelSize: Tokens.fontSizeXs
            opacity: middle.shown
            color: Tokens.color.textContrastHigh

            Binding {
                target: middle
                property: "textEnd"
                value: part.x + part.implicitWidth
                when: part.last
            }
        }
    }
}
