pragma ComponentBehavior: Bound

import QtQuick

// A short display that takes the place of a bar control, such as the clock, after a key: its icon, meter and value in
// one line (ReadoutFace), as wide as they are; the word is only said. The two swap as a live tile shows a new status
// (navigation.md, "A short indicator in place of a control"; rekta.js indicate(), tileUpdate()): what the control says
// leaves upwards while the display rises from below (Peek); after the last key it stays duration-level, then they change
// back the same way. Under reduced motion the two change at once. The bar keeps `room` free for the display from the
// start of one change to the start of the other, where Rekta swaps the content; the neighbours glide aside and back
// (motion.md, "Resize and re-flow"). `press()` is a key: the first brings the display, every later one
// only keeps it. `say()` announces news politely while it shows, as a live region does.
Item {
    id: display

    // The control the display takes the place of.
    required property Item replaces
    property string word
    property string icon
    // 0 to 1, or -1 to show `valueText` alone.
    property real level: -1
    property string valueText
    readonly property string spoken: `${word} ${valueText}`
    // From the first key until the hold after the last one has passed; set by `press()` and the hold alone.
    property bool shown: false
    // False while the display alone speaks in its place: under a full-screen window, even while the bar slides away.
    property bool speaks: true
    property alias phase: peek.phase
    // The direction of the change running or last run.
    property bool toDisplay: false
    // The width the bar keeps free for the display in place of the control's own.
    readonly property real room: toDisplay ? implicitWidth : 0
    // How far below its place the part that comes still is, and how far above it the one that goes, as shares of its
    // height.
    readonly property real below: Tokens.peekTravel * (1 - peek.rising)
    readonly property real above: -Tokens.peekTravel * peek.leaving

    signal announced(string words, int politeness)

    // A key; the change itself follows `shown`.
    function press() {
        shown = true;
        hold.restart();
    }

    function say(words: string) {
        if (!shown || !speaks)
            return;
        display.Accessible.announce(words, Accessible.Polite);
        display.announced(words, Accessible.Polite);
    }

    // A change in progress ends before the next one starts, so a key during the way back waits for it.
    function swap() {
        if (leaf.running || toDisplay === shown)
            return;
        // Before the direction, or the part about to come would show whole for a moment.
        peek.phase = 0;
        toDisplay = shown;
        leaf.restart();
    }

    implicitWidth: face.implicitWidth
    implicitHeight: face.implicitHeight
    x: replaces.x + (replaces.width - width) / 2
    y: replaces.y + (replaces.height - height) / 2
    visible: opacity > 0
    opacity: toDisplay ? peek.rising : 1 - peek.leaving
    transform: Translate {
        y: display.height * (display.toDisplay ? display.below : display.above)
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: spoken
    // On its way out it is only a picture of what stood there.
    Accessible.ignored: !toDisplay

    onShownChanged: swap()

    Peek {
        id: peek
    }

    Binding {
        target: display.replaces
        property: "opacity"
        value: display.toDisplay ? 1 - peek.leaving : peek.rising
    }

    Binding {
        target: display.replaces
        property: "enabled"
        value: !display.shown
    }

    property Translate replacesShift: Translate {
        y: display.replaces.height * (display.toDisplay ? display.above : display.below)
    }

    Component.onCompleted: replaces.transform = Array.from(replaces.transform).concat([replacesShift])

    Timer {
        id: hold

        objectName: "hold"
        interval: Tokens.durationLevel

        onTriggered: display.shown = false
    }

    NumberAnimation {
        id: leaf

        objectName: "leaf"
        target: peek
        property: "phase"
        from: 0
        to: 1
        duration: Tokens.durationModerate

        onRunningChanged: display.swap()
    }

    ReadoutFace {
        id: face

        anchors.fill: parent
        icon: display.icon
        level: display.level
        valueText: display.valueText
    }
}
