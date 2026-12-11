import QtQuick

// A toggle switch, the Metro way (forms.md, "Inputs"): it acts at once. A square frame, an ink fill growing from
// the leading edge when on whatever the accent (colour.md:275–282), a solid ink bar as the thumb, and the state word
// beside it.
Item {
    id: toggle

    property bool checked: false
    property string label
    property string onWord: "on"
    property string offWord: "off"
    property string disabledReason
    readonly property bool disabled: disabledReason !== ""
    readonly property color frame: disabled ? Tokens.color.disabled : Tokens.color.textPrimary

    signal toggled

    function activate() {
        if (disabled)
            return;
        checked = !checked;
        toggled();
    }

    // The reason stands beside the switch on the word's line while it fits the width, else below, wrapped within the
    // width (the hint is inline after the control, forms.md, "Disabled controls say why").
    readonly property real lineHeight: Math.max(Tokens.controlHeight, row.height)
    readonly property bool whyBeside: row.width + Tokens.spaceS + why.implicitWidth <= width

    implicitWidth: row.implicitWidth + (disabled ? Tokens.spaceS + why.implicitWidth : 0)
    implicitHeight: disabled && !whyBeside ? why.y + why.height : lineHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Switch
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: label
    Accessible.description: disabledReason
    Accessible.onToggleAction: activate()
    Accessible.onPressAction: activate()
    Keys.onSpacePressed: activate()

    TapHandler {
        onTapped: toggle.activate()
    }

    HoverHandler {
        cursorShape: toggle.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor
    }

    Row {
        id: row

        y: (toggle.lineHeight - height) / 2
        spacing: Tokens.spaceS

        Text {
            objectName: "label"
            anchors.verticalCenter: parent.verticalCenter
            visible: toggle.label !== ""
            // `.rk-toggle-label { margin-right: space-s }` on top of the row's gap (rekta.css:514, :532)
            rightPadding: Tokens.spaceS
            text: toggle.label
            font.family: Tokens.fontSans
            font.features: Typeface.features
            font.pixelSize: Tokens.fontSizeS
            font.weight: Tokens.fontWeightSemibold
            color: toggle.disabled ? Tokens.color.disabled : Tokens.color.textPrimary
        }

        Rectangle {
            id: track

            objectName: "track"
            anchors.verticalCenter: parent.verticalCenter
            width: Geometry.toggleWidth
            height: Geometry.toggleHeight
            color: "transparent"
            border.width: Geometry.toggleBorder
            border.color: toggle.frame

            Rectangle {
                objectName: "fill"
                readonly property real inset: Geometry.toggleBorder + Geometry.togglePadding

                x: inset
                y: inset
                width: toggle.checked ? track.width - 2 * inset - (Geometry.toggleThumb + Geometry.togglePadding) : 0
                height: track.height - 2 * inset
                color: toggle.disabled ? Tokens.color.disabled : Tokens.color.textPrimary

                Behavior on width {
                    NumberAnimation {
                        duration: Tokens.durationShort
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Tokens.easeBase
                    }
                }
            }

            Rectangle {
                objectName: "thumb"
                x: toggle.checked ? track.width - width : 0
                width: Geometry.toggleThumb
                height: track.height
                color: toggle.frame

                Behavior on x {
                    NumberAnimation {
                        duration: Tokens.durationShort
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Tokens.easeBase
                    }
                }
            }

            FocusRing {
                objectName: "ring"
                shown: toggle.activeFocus
            }
        }

        Text {
            id: word

            objectName: "word"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(implicitWidth, Geometry.toggleWordWidth * font.pixelSize)
            text: toggle.checked ? toggle.onWord : toggle.offWord
            font.family: Tokens.fontSans
            font.features: Typeface.features
            font.pixelSize: Tokens.fontSizeS
            font.weight: Tokens.fontWeightRegular
            color: toggle.disabled ? Tokens.color.disabled : Tokens.color.textContrastHigh
        }
    }

    Hint {
        id: why

        objectName: "why"
        x: toggle.whyBeside ? row.width + Tokens.spaceS : 0
        y: toggle.whyBeside ? row.y + word.y + word.baselineOffset - baselineOffset : toggle.lineHeight + Tokens.spaceXs
        width: toggle.whyBeside ? implicitWidth : toggle.width
        visible: toggle.disabled
        text: toggle.disabledReason
    }
}
