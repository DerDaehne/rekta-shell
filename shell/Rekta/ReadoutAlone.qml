import QtQuick

// A short display with no bar to stand in, in a glass of its own along the bottom edge: the same line of icon, meter and
// value as in the bar (ReadoutLeaf), the bar's padding around it; the word is only said. It comes only while `away`
// holds, the bar being out of sight. It rises from below the glass edge with a fade, as a compact toast does
// (rekta.css:1401–1406, :1470–1471, :1623; motion.md:166) and the bar's mode change (rekta.css:1170–1171; motion.md:164),
// and goes back down after the last key and its hold. `press()` is a key: the first brings the display, every later one
// only keeps it, and one during the way back turns it round. `say()` announces news politely while it shows, as a live
// region does (navigation.md, "A short indicator in place of a control").
// ponytail: a new layer surface takes some 60ms to its first frame, so the way in starts with that frame; should no frame
// ever come the display stays at its start until its hold runs out, then goes.
Item {
    id: alone

    // What it says, as ReadoutLeaf has it.
    property var info: ({ subject: "", word: "", icon: "", level: -1, text: "", spoken: "" })
    // The bar is out of sight, so the display has to stand by itself; when it ends the display is gone at once.
    property bool away: false
    // From the first key to the end of the way back: the host maps its surface only then.
    readonly property bool mapped: shown || leaving
    // At rest on screen: the glass does not move, so the compositor may blur behind it.
    readonly property bool settled: shown && entry === 1
    readonly property alias glass: glass
    property bool shown: false
    readonly property alias leaving: passage.leaving
    property alias entry: passage.entry
    // A new surface has no frame yet; the way in waits for its first.
    property bool awaitsFrame: false

    signal announced(string words, int politeness)

    function press() {
        if (!away)
            return;
        if (shown)
            hold.restart();
        else
            arrive();
    }

    // `mapped` stays true across every change of state: the one that ends is left last.
    function arrive() {
        const fresh = !mapped;
        shown = true;
        passage.arrive();
        hold.restart();
        if (!fresh || !Window.window || !passage.arriving)
            return;
        passage.pause();
        awaitsFrame = true;
    }

    function say(words: string) {
        if (!shown)
            return;
        alone.Accessible.announce(words, Accessible.Polite);
        alone.announced(words, Accessible.Polite);
    }

    // Goes before the hold has passed.
    function leave() {
        if (!shown)
            return;
        hold.stop();
        depart();
    }

    function depart() {
        awaitsFrame = false;
        passage.leave();
        shown = false;
    }

    function vanish() {
        hold.stop();
        passage.halt();
        awaitsFrame = false;
        entry = 0;
        shown = false;
    }

    implicitWidth: content.implicitWidth + 2 * Tokens.spaceM
    implicitHeight: Tokens.appbarHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: info.spoken

    onInfoChanged: content.show(info, shown)
    onAwayChanged: {
        if (!away)
            vanish();
    }

    Connections {
        target: alone.Window.window

        function onFrameSwapped() {
            if (!alone.awaitsFrame)
                return;
            alone.awaitsFrame = false;
            passage.resume();
        }
    }

    Timer {
        id: hold

        objectName: "hold"
        interval: Tokens.durationLevel

        onTriggered: alone.depart()
    }

    Passage {
        id: passage

        objectName: "passage"
        entry: 0
        arriveTime: Tokens.durationModerate
    }

    Rectangle {
        id: glass

        objectName: "glass"
        visible: alone.mapped
        width: parent.width
        height: Tokens.appbarHeight
        y: (1 - alone.entry) * Geometry.toastRise
        opacity: alone.entry
        color: Tokens.color.glass

        ReadoutLeaf {
            id: content

            objectName: "content"
            x: Tokens.spaceM
            width: implicitWidth
            height: parent.height
        }
    }
}
