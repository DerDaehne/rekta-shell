import QtQuick

// The keyboard focus ring of the item it is declared in. On a fill (a status tile, the accent) it sits inside in the
// fill's text colour, which clears AA on every fill; on a neutral ground it sits outside in `focus` (accessibility.md,
// "Focus on fills"). It is the keyboard's and never stands for "chosen" ("When the ring shows"): KeyboardHand decides for
// every ring, and a control only says when it has the focus.
Rectangle {
    property bool onFill: false
    // The text colour on the fill; only used on a fill.
    property color ink: Tokens.color.textPrimary
    // Shown while the item has keyboard focus.
    property bool shown: parent ? parent.activeFocus : false
    // A field with a caret shows it after a press too, since the next key goes there.
    property bool caret: false
    // The entry of a list that Enter would take: under more contrast its tint is too quiet alone, so it wears the ring
    // after a press too.
    property bool entry: false
    readonly property bool outlastsPress: caret || (entry && Prefs.moreContrast)

    // Like CSS outline-offset: where the ring starts, outward from the edge (negative: inside).
    property real offset: onFill ? -Geometry.focusRingInsetOnFill : Geometry.focusRingOffset

    anchors.fill: parent
    anchors.margins: -(offset + border.width)
    z: 1
    visible: shown && (KeyboardHand.leads || outlastsPress)
    color: "transparent"
    border.width: Geometry.focusRingWidth
    border.color: onFill ? ink : Tokens.color.focus
}
