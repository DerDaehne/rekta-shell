import QtQuick

// A toggle button (forms.md:118–133; rekta.css:373–384): one frequent state that a press switches at once, for a
// compact row of them. Its icon beside its word, the state word below in xs. Pressed, it takes an ink fill with
// ground-coloured words whatever the accent, as a chosen segment does (colour.md:275–282); not pressed, it is a quiet
// button. The fill eases in and out like every button's background (rekta.css:360) and a press sinks it (rekta.css:363);
// its frame is transparent, and more contrast colours it in its word's colour (rekta.css:1639). Focus and a disabled
// reason are every button's: the ring shows only for the keyboard, and disabled it keeps its state (pressed, a
// disabled fill) and says why below. Its place gives its width; words too long for it are cut. It has one action:
// what belongs to the state (the networks behind wireless) is in the level its area opens, never a second part of the
// button (forms.md:125–129).
Item {
    id: toggleButton

    property string text
    property string icon
    property bool checked: false
    property string onWord: "on"
    property string offWord: "off"
    // A short value that stands for the state, such as the network's name. It is read with the name; on and off are not,
    // as the pressed state says them.
    property string value
    property string disabledReason
    readonly property bool disabled: disabledReason !== ""
    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed
    readonly property string stateWord: value !== "" ? value : checked ? onWord : offWord
    readonly property color ink: {
        if (disabled)
            return checked ? Tokens.color.bg : Tokens.color.disabled;
        if (checked)
            return Tokens.color.bg;
        return hovered ? Tokens.color.textPrimary : Tokens.color.textContrastHigh;
    }
    // From the outer edge to the content: the frame and the padding (rekta.css:358).
    readonly property real inner: Geometry.buttonBorder + Tokens.controlPadding

    signal toggled

    function toggle() {
        if (disabled)
            return;
        checked = !checked;
        toggled();
    }

    // Untyped, so a test can hand it a held key.
    function handleKey(event: var) {
        if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key))
            return;
        event.accepted = true;
        // A held key switches once.
        if (!event.isAutoRepeat)
            toggle();
    }

    implicitWidth: 2 * inner + Geometry.iconSize + Tokens.spaceS + Math.max(word.implicitWidth, stateLine.implicitWidth)
    implicitHeight: box.height + (disabled ? Tokens.spaceXs + why.height : 0)
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: value !== "" ? `${text} ${value}` : text
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.description: disabledReason
    Accessible.onPressAction: toggle()
    Accessible.onToggleAction: toggle()

    Keys.onPressed: event => handleKey(event)

    Item {
        id: box

        objectName: "box"
        width: toggleButton.width
        // No padding above or below: the two lines may make it taller than the control height (rekta.css:358, :382).
        height: Math.max(Tokens.controlHeight, 2 * Geometry.buttonBorder + word.height + stateLine.height)
        scale: toggleButton.pressed && !toggleButton.disabled ? Tokens.rowPressScale : 1

        Behavior on scale {
            NumberAnimation {
                duration: Tokens.durationPress
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeBase
            }
        }

        Rectangle {
            objectName: "fill"
            anchors.fill: parent
            color: toggleButton.disabled ? Tokens.color.disabled : Tokens.color.textPrimary
            opacity: toggleButton.checked ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
        }

        // Hover and press lay `hover` over it, never on a disabled one; pressed, it is an image over the ink and
        // comes at once (rekta.css:378, :1412).
        Rectangle {
            objectName: "press"
            anchors.fill: parent
            color: Tokens.color.hover
            opacity: (toggleButton.hovered || toggleButton.pressed) && !toggleButton.disabled ? 1 : 0

            Behavior on opacity {
                enabled: !toggleButton.checked

                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
        }

        Rectangle {
            objectName: "frame"
            anchors.fill: parent
            color: "transparent"
            border.width: Geometry.buttonBorder
            border.color: {
                if (toggleButton.checked)
                    return toggleButton.disabled ? Tokens.color.disabled : Tokens.color.textPrimary;
                return Tokens.moreContrast ? toggleButton.ink : "transparent";
            }
        }

        Icon {
            objectName: "glyph"
            x: toggleButton.inner
            anchors.verticalCenter: parent.verticalCenter
            size: Geometry.iconSize
            name: toggleButton.icon
            color: toggleButton.ink
        }

        Column {
            x: toggleButton.inner + Geometry.iconSize + Tokens.spaceS
            anchors.verticalCenter: parent.verticalCenter
            width: toggleButton.width - toggleButton.inner - x

            TextRole {
                id: word

                objectName: "word"
                width: parent.width
                text: toggleButton.text
                elide: Text.ElideRight
                font.pixelSize: Tokens.fontSizeS
                font.weight: Tokens.fontWeightSemibold
                color: toggleButton.ink

                OverflowTip {}
            }

            TextRole {
                id: stateLine

                objectName: "state"
                width: parent.width
                text: toggleButton.stateWord
                elide: Text.ElideRight
                lineHeightFactor: Tokens.lineHeightCompact
                font.pixelSize: Tokens.fontSizeXs
                font.weight: Tokens.fontWeightRegular
                color: toggleButton.ink

                OverflowTip {}
            }
        }

        FocusRing {
            objectName: "ring"
            shown: toggleButton.activeFocus
        }

        TapHandler {
            id: tap

            // A slow click is still a click.
            longPressThreshold: 0

            onTapped: toggleButton.toggle()
        }

        HoverHandler {
            id: hover

            cursorShape: toggleButton.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor
        }
    }

    Hint {
        id: why

        objectName: "why"
        y: box.height + Tokens.spaceXs
        width: toggleButton.width
        visible: toggleButton.disabled
        text: toggleButton.disabledReason
    }
}
