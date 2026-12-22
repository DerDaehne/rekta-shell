import QtQuick

// The tooltip (navigation.md, "Tooltips"; rekta.css:634–641): a small ink strip, like a toast, xs semibold in the
// ground colour, above its control or below it where there is no room. It draws the tip Tips holds and comes in like a
// floating surface, again for each control; it leaves at once and never takes the pointer.
// ponytail: Rekta's comes over duration-short on ease-landing (rekta.css:639); take them. The host floats one above
// each window and places it with Placement.tip, which also gives its side; each draws only a tip whose control is in
// its own window.
Rectangle {
    id: tooltip

    property Item target: Tips.target && Tips.target.Window.window === Window.window ? Tips.target : null
    property string text: Tips.text
    readonly property bool open: target !== null
    // "above" or "below" its control, from Placement.tip.
    property string side: "above"
    // The window it has to fit in.
    property size area: Qt.size(Window.width, Window.height)
    // Runs from 0 to 1 as it comes in.
    property real entry: 1
    readonly property real shift: (1 - entry) * (side === "above" ? Geometry.floatShift : -Geometry.floatShift)
    readonly property real maxWidth: Math.min(Geometry.tipMaxWidth, area.width - 2 * Tokens.spaceM)

    implicitWidth: Math.min(maxWidth, words.implicitWidth + 2 * Tokens.spaceS)
    implicitHeight: words.height + 2 * Geometry.tipPaddingY
    visible: open
    z: Tokens.layerFloat
    opacity: entry
    color: Tokens.color.textPrimary
    transform: Translate {
        y: tooltip.shift
    }
    Accessible.role: Accessible.ToolTip
    Accessible.name: text

    onTargetChanged: {
        comingIn.stop();
        entry = 1;
        if (target)
            comingIn.start();
    }

    NumberAnimation {
        id: comingIn

        objectName: "comingIn"
        target: tooltip
        property: "entry"
        from: 0
        to: 1
        duration: Tokens.durationFloat
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeIn
    }

    TextRole {
        id: words

        objectName: "words"
        x: Tokens.spaceS
        y: Geometry.tipPaddingY
        width: tooltip.width - 2 * Tokens.spaceS
        text: tooltip.text
        // Its words as they are written, as rekta.js puts them in as text (:3463): a cut text's words never turn into
        // markup in its tip.
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: Tokens.fontSizeXs
        font.weight: Tokens.fontWeightSemibold
        lineHeightFactor: Tokens.lineHeightCompact
        color: Tokens.color.bg
    }
}
