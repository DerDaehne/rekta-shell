import QtQuick

// A toggle switch, the Metro way (forms.md, "Inputs"): it acts at once. A square frame, an ink fill growing from
// the leading edge when on whatever the accent (colour.md:275–282), a solid ink bar as the thumb, and the state word
// beside it. As a row (forms.md:137–145; rekta.css:597–606) its name leads and the switch ends the row: the whole row is
// one control, which takes the press, the tint and the focus ring.
Item {
    id: toggle

    property bool checked: false
    property string label
    property string onWord: "on"
    property string offWord: "off"
    property string disabledReason
    // What the control is for, read after its name (`aria-describedby`), for a page that shows it elsewhere or not at all.
    property string description
    // The page places the reason itself, once for several controls (forms.md, `data-rk-why`); it is still read here.
    property bool whyElsewhere: false
    property bool asRow: false
    readonly property bool disabled: disabledReason !== ""
    readonly property color frame: disabled ? Tokens.color.disabled : Tokens.color.textPrimary

    signal toggled

    function activate() {
        if (disabled)
            return;
        checked = !checked;
        toggled();
    }

    // A held key switches once.
    function handleSpace(event: var) {
        if (!event.isAutoRepeat)
            activate();
    }

    // The reason stands beside the switch on the word's line while it fits the width, else below, wrapped within the
    // width (the hint is inline after the control, forms.md, "Disabled controls say why").
    readonly property real lineHeight: Math.max(Tokens.controlHeight, row.height)
    // The switch and its word with the gaps before them, which end a row.
    readonly property real ends: Tokens.spaceS + track.width + Tokens.spaceS + word.width
    readonly property bool saysWhy: disabled && !whyElsewhere
    readonly property bool whyBeside: row.width + Tokens.spaceS + why.implicitWidth <= width

    implicitWidth: (asRow ? words.implicitWidth + ends : row.implicitWidth) + (saysWhy && !asRow ? Tokens.spaceS + why.implicitWidth : 0)
    implicitHeight: saysWhy && !whyBeside ? why.y + why.height : lineHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Switch
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: label
    Accessible.description: [disabledReason, description].filter(words => words !== "").join(". ")
    Accessible.onToggleAction: activate()
    Accessible.onPressAction: activate()
    Keys.onSpacePressed: event => handleSpace(event)

    TapHandler {
        id: tap

        // A slow click is still a click.
        longPressThreshold: 0
        onTapped: toggle.activate()
    }

    HoverHandler {
        id: hover

        cursorShape: toggle.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor
    }

    Row {
        id: row

        y: (toggle.lineHeight - height) / 2
        spacing: Tokens.spaceS

        Text {
            id: words

            objectName: "label"
            width: toggle.asRow ? Math.max(0, toggle.width - toggle.ends) : implicitWidth
            wrapMode: toggle.asRow ? Text.Wrap : Text.NoWrap
            anchors.verticalCenter: parent.verticalCenter
            visible: toggle.label !== ""
            // `.rk-toggle-label { margin-right: space-s }` on top of the row's gap (rekta.css:575, :593)
            rightPadding: toggle.asRow ? 0 : Tokens.spaceS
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
                parent: toggle.asRow ? line : track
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

    // Its words stand on the edge the rows around it keep, so the tint reaches space-s past it (rekta.css:599–602).
    Item {
        id: line

        z: -1
        objectName: "line"
        width: toggle.width
        height: toggle.lineHeight
        visible: toggle.asRow

        Tint {
            objectName: "tint"
            anchors.leftMargin: -Tokens.spaceS
            anchors.rightMargin: -Tokens.spaceS
            lit: (hover.hovered || tap.pressed) && !toggle.disabled
        }
    }

    Hint {
        id: why

        objectName: "why"
        x: toggle.whyBeside ? row.width + Tokens.spaceS : 0
        y: toggle.whyBeside ? row.y + word.y + word.baselineOffset - baselineOffset : toggle.lineHeight + Tokens.spaceXs
        width: toggle.whyBeside ? implicitWidth : toggle.width
        visible: toggle.saysWhy
        text: toggle.disabledReason
    }
}
