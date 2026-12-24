pragma ComponentBehavior: Bound

import QtQuick

// A short display that takes the middle of the bar for a moment after a key or a command: the running things and the
// clock leave as one, and the display stands in their place, as wide as what it says (ReadoutLeaf); the word is only said.
// The two swap as a live tile shows a new status (navigation.md, "A short indicator in place of a control"; rekta.js
// indicate(), tileUpdate()): what stood there leaves upwards while the display rises from below (Peek); after the last key
// it stays duration-level. Under reduced motion they change at once. The bar keeps `room` free for the display from the
// start of one change to the start of the other; where that is more than the unit's own, the neighbours glide aside and
// back (motion.md, "Resize and re-flow"). `press()` is a key: the first brings the display, every later one only keeps it.
// `say()` announces news politely while it shows, as a live region does.
//
// Deliberate deviations: Rekta's display takes the place of one control and that control is off meanwhile, and it brings
// it back in one piece. Here the whole unit gives way; its controls stay in place unseen, take every press and keep the
// focus, and a press brings them back at once; and they come back in a short wave, front to back, duration-greet apart.
//
// A change never jumps: one may start as soon as what leaves in the change before has gone, and what has only partly come
// by then leaves from where it stands.
Item {
    id: display

    // The controls it takes the place of, front first (AppBar.unitItems).
    required property list<AppBarButton> replaces
    // What it says, as ReadoutLeaf has it.
    property var info: ({ subject: "", word: "", icon: "", level: -1, text: "", spoken: "" })
    // From the first key until the hold after the last one has passed; set by `press()`, `leave()` and the hold alone.
    property bool shown: false
    // False while the display alone speaks in its place: under a full-screen window, even while the bar slides away.
    property bool speaks: true
    // The change running or last run: where it stands, in lengths of duration-moderate, and its direction.
    property alias phase: peek.phase
    property bool toDisplay: false
    // The room the bar keeps free for the display.
    readonly property real room: toDisplay ? implicitWidth : 0
    // How much of it shows, and how far below its place it stands, as a share of peek-travel; above it below 0.
    property real standing: 0
    property real lift: 1
    // Where the change found what leaves in it: a control not in it stood in its place.
    property var foundControls: new Map()
    property var foundDisplay: ({ standing: 1, lift: 0 })
    // The step of each control in the wave back; one that comes later is not in it and stands in its place.
    property var steps: new Map()
    readonly property real stepLength: Tokens.durationModerate > 0 ? Tokens.durationGreet / Tokens.durationModerate : 0
    readonly property var inPlace: ({ standing: 1, lift: 0 })

    signal announced(string words, int politeness)

    // A key; the change itself follows `shown`.
    function press() {
        shown = true;
        hold.restart();
    }

    // The unit comes back before the hold has passed.
    function leave() {
        hold.stop();
        shown = false;
    }

    function say(words: string) {
        if (!shown || !speaks)
            return;
        display.Accessible.announce(words, Accessible.Polite);
        display.announced(words, Accessible.Polite);
    }

    // Starts the change `shown` asks for, once what leaves in the one before has gone.
    function swap() {
        if (toDisplay === shown || (leaf.running && peek.phase < Geometry.peekOutShare))
            return;
        foundControls = new Map(replaces.map(control => [control, stand(control)]));
        foundDisplay = stand(display);
        steps = new Map(replaces.filter(control => control.visible).map((control, step) => [control, step]));
        toDisplay = shown;
        if (toDisplay)
            content.show(info, false);
        peek.phase = 0;
        follow();
        leaf.restart();
    }

    function stand(part: var): var {
        return { standing: part.standing, lift: part.lift };
    }

    function leaving(found: var): var {
        const left = peek.leavingAt(peek.phase);
        return { standing: found.standing * (1 - left), lift: found.lift - left };
    }

    function rising(ownPhase: real): var {
        const risen = peek.risingAt(ownPhase);
        return { standing: risen, lift: 1 - risen };
    }

    function comingBack(control: AppBarButton): var {
        return steps.has(control) ? rising(peek.phase - steps.get(control) * stepLength) : inPlace;
    }

    function follow() {
        Object.assign(display, toDisplay ? rising(peek.phase) : leaving(foundDisplay));
        for (const control of replaces)
            Object.assign(control, toDisplay ? leaving(foundControls.get(control) ?? inPlace) : comingBack(control));
    }

    // On its way out the display is a picture of what stood there.
    function takeInfo() {
        if (toDisplay)
            content.show(info, true);
    }

    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    x: Math.round((parent.width - width) / 2)
    y: Math.round((parent.height - height) / 2)
    visible: standing > 0
    opacity: standing
    transform: Translate {
        y: Tokens.peekTravel * display.height * display.lift
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: content.info.spoken
    Accessible.ignored: !toDisplay

    onInfoChanged: takeInfo()
    onShownChanged: swap()
    onReplacesChanged: follow()

    Peek {
        id: peek

        onPhaseChanged: {
            display.follow();
            // Later: a change cannot start anew from within its own step.
            if (display.toDisplay !== display.shown)
                Qt.callLater(display.swap);
        }
    }

    Timer {
        id: hold

        objectName: "hold"
        interval: Tokens.durationLevel

        onTriggered: display.shown = false
    }

    NumberAnimation {
        id: leaf

        readonly property real length: display.toDisplay ? 1 : 1 + Math.max(0, display.steps.size - 1) * display.stepLength

        objectName: "leaf"
        target: peek
        property: "phase"
        from: 0
        to: length
        duration: length * Tokens.durationModerate

        onRunningChanged: display.swap()
    }

    // A press on one of the controls, unseen or not, wants the unit.
    Instantiator {
        model: display.replaces

        delegate: Connections {
            required property AppBarButton modelData

            target: modelData

            function onPressedChanged() {
                display.leave();
            }

            function onClicked() {
                display.leave();
            }
        }
    }

    ReadoutLeaf {
        id: content

        objectName: "content"
        anchors.fill: parent
    }
}
