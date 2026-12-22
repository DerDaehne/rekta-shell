import QtQuick
import "Status.js" as Status

// A button is its word (forms.md, "Buttons"; rekta.css:363–408). One height per density; the kind ranks it, not its
// size: the primary takes the accent, a destructive one puts the error square before its word and is never filled.
// The frame is there, transparent, so more contrast only colours it and nothing moves (rekta.css:363–366, :1718); a
// press sinks the whole button (rekta.css:372, :377). A running action says what it does at the same width and runs
// the line under it (states.md, "Pending actions"); a button that cannot act stays focusable and says why beside it
// (forms.md, "Disabled controls say why"). A click gives no focus, so the ring shows only for the keyboard, like
// :focus-visible.
Row {
    id: button

    property string text
    // A glyph before the words; without words the button is square (see IconButton).
    property string icon
    // "" (framed) | primary | quiet | destructive
    property string variant: ""
    property bool pending: false
    property string pendingText: `${text}…`
    property string disabledReason
    // The words of its tooltip (navigation.md, "Tooltips"): a name the glyph stands for, or a shortcut.
    property string tip
    // In a list row or a table an icon button takes the row's height; there the row says why it cannot act, below its
    // controls, as a hairline row wraps (rekta.css:89), so the reason is not said again beside each button.
    property bool inRow: false
    // A running action refuses clicks but keeps its colours (rekta.css:384–386).
    readonly property bool refuses: pending || disabledReason !== ""
    readonly property bool disabled: disabledReason !== "" && !pending
    // In an actions row the row says why, after its controls (rekta.css:478).
    readonly property bool inActions: (parent?.parent as Actions) !== null
    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed
    readonly property bool destructive: variant === "destructive"
    // The primary block keeps its accent frame; under more contrast every other button takes its word's colour.
    readonly property color frameColor: {
        if (variant === "primary" && !disabled)
            return Tokens.color.accent;
        return Tokens.moreContrast ? ink : "transparent";
    }
    readonly property color ink: {
        if (disabled)
            return Tokens.color.disabled;
        switch (variant) {
        case "primary":
            return Tokens.color.textOnAccent;
        case "quiet":
            return hovered ? Tokens.color.textPrimary : Tokens.color.textContrastHigh;
        default:
            return Tokens.color.textPrimary;
        }
    }

    signal clicked

    // Every way of pressing the button ends here; it acts only when it may.
    function click() {
        if (!refuses)
            clicked();
    }

    // A row has no baseline of its own; the words' lines the button up with text beside it.
    baselineOffset: box.y + box.baselineOffset
    spacing: Tokens.spaceS
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: pending ? pendingText : text
    Accessible.description: disabledReason
    Accessible.onPressAction: click()

    // Focus the keyboard gives shows the tip at once; focus a pointer gave, behind hidden rings, does not
    // (`:focus-visible`, rekta.js:3498).
    onActiveFocusChanged: {
        if (tip === "")
            return;
        if (activeFocus && !ring.hiddenByHost)
            Tips.show(box, tip);
        else
            Tips.leave(box);
    }

    // A tip that changes while it shows or waits to, such as one naming what a press does next, says its new words.
    onTipChanged: {
        if (tip === "")
            Tips.leave(box);
        else if (Tips.target === box)
            Tips.show(box, tip);
        else if (Tips.waiting === box)
            Tips.waitingText = tip;
    }

    Keys.onPressed: event => {
        if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key))
            return;
        event.accepted = true;
        // A held key acts once.
        if (!event.isAutoRepeat)
            click();
    }

    Item {
        id: box

        readonly property bool square: button.text === ""
        readonly property real side: Math.max(Tokens.controlHeight, Prefs.systemHasTouch ? Tokens.touchTarget : 0)
        readonly property real glyph: button.icon !== "" ? Geometry.buttonGlyph + Tokens.spaceS : 0
        readonly property real mark: button.destructive ? Geometry.tagMark + Tokens.spaceS : 0

        objectName: "box"
        anchors.verticalCenter: parent.verticalCenter
        // The words' baseline, so the reason beside it sits on the same line.
        baselineOffset: content.y + label.y + label.baselineOffset
        // Pending keeps at least the width the resting label gave it, like rekta.js pending() sets min-width.
        width: square ? side : mark + Math.max(glyph + resting.implicitWidth, (button.pending ? 0 : glyph) + label.implicitWidth) + 2 * (Tokens.controlPadding + Geometry.buttonBorder)
        height: square ? side : Tokens.controlHeight
        // Pressed, it sinks and comes back over the same time; a button that cannot act does not. ponytail: Rekta's comes
        // back over duration-short (rekta.css:372, :377); take it.
        scale: button.pressed && !button.refuses ? Tokens.rowPressScale : 1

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
            color: button.variant === "primary" && !button.disabled ? Tokens.color.accent : "transparent"
        }

        // Hover and press lay `hover` over the fill; never on a disabled button.
        Rectangle {
            objectName: "press"
            anchors.fill: parent
            color: Tokens.color.hover
            opacity: (button.hovered || button.pressed) && !button.disabled ? 1 : 0

            // The primary's overlay changes at once. ponytail: Rekta's fades over duration-short (rekta.css:372, :379–380,
            // :1481); take that.
            Behavior on opacity {
                enabled: button.variant !== "primary"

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
            border.color: button.frameColor
        }

        Row {
            id: content

            anchors.centerIn: parent
            spacing: Tokens.spaceS

            // `.rk-btn[data-status='error']::before` (rekta.css:383), a tag's square; it stays while the action runs.
            Rectangle {
                objectName: "mark"
                anchors.verticalCenter: parent.verticalCenter
                visible: button.destructive
                width: Geometry.tagMark
                height: width
                color: button.disabled ? Tokens.color.disabled : Tokens.color.statusErrorFull
            }

            Icon {
                objectName: "glyph"
                anchors.verticalCenter: parent.verticalCenter
                // rekta.js pending() replaces the whole content, glyph included, with the words.
                visible: button.icon !== "" && !button.pending
                name: button.icon
                size: Geometry.buttonGlyph
                color: button.ink
            }

            Text {
                id: label

                objectName: "label"
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: button.pending ? button.pendingText : button.text
                textFormat: Text.PlainText
                font.family: Tokens.fontSans
                font.features: Typeface.features
                font.pixelSize: Tokens.fontSizeS
                font.weight: Tokens.fontWeightSemibold
                color: button.ink
            }
        }

        Text {
            id: resting

            visible: false
            text: button.text
            textFormat: Text.PlainText
            font: label.font
        }

        // `inset: auto 0 -6px` on the padding box (rekta.css:1004): under the button, as wide as inside its frame.
        BusyLine {
            objectName: "pendingLine"
            x: Geometry.buttonBorder
            y: box.height - Geometry.buttonBorder + Geometry.pendingLineBelow - height
            width: box.width - 2 * Geometry.buttonBorder
            busy: button.pending
            // pending() takes the line away with the label (rekta.js:2303–2323): no busy-min under a button, and a
            // new run waits busy-delay again. ponytail: at once; Rekta's fades out over duration-short (rekta.css:982–985).
            onBusyChanged: {
                if (!busy)
                    shown = false;
            }
        }

        // On a status fill the ring takes the text colour, which clears AA there (rekta.css:1405).
        FocusRing {
            id: ring

            objectName: "ring"
            shown: button.activeFocus
            border.color: Status.onStatusFill(button) ? Tokens.color.textPrimary : Tokens.color.focus
        }

        TapHandler {
            id: tap

            // A slow click is still a click: no long press on a button.
            longPressThreshold: 0

            onTapped: button.click()
            onPressedChanged: {
                if (pressed)
                    Tips.hide();
            }
        }

        HoverHandler {
            id: hover

            cursorShape: button.pending ? Qt.BusyCursor : button.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor

            // Only a mouse or pen hovers, so touch never brings the tip.
            onHoveredChanged: {
                if (button.tip === "")
                    return;
                if (hovered)
                    Tips.rest(box, button.tip);
                else
                    Tips.leave(box);
            }
        }
    }

    Hint {
        objectName: "why"
        anchors.baseline: box.baseline
        visible: button.disabledReason !== "" && !button.inActions && !button.inRow
        text: button.disabledReason
    }
}
