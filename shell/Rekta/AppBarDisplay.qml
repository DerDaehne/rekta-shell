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
// focus, and a press on one or the focus moving to one brings them back at once; and they come back in a short wave, front
// to back, duration-greet apart.
//
// A change never waits and never jumps. While something still leaves in the one before, that one turns round: everything
// goes back the way it came. Once it has gone, the next change starts, and what has only partly come leaves from where it
// stands.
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
    // It has turned round: `phase` runs back to 0.
    property bool turned: false
    // Where the change before stood when this one began: at its end, or earlier if this one cut it short.
    property real leftAt: 1
    // The room the bar keeps free for the display.
    readonly property real room: toDisplay ? implicitWidth : 0
    // How much of it shows, and how far below its place it stands, as a share of peek-travel; above it below 0.
    property real standing: 0
    property real lift: 1
    // Where the change found what leaves in it.
    property var foundControls: new Map()
    property var foundDisplay: ({ standing: 1, lift: 0 })
    // The phase at which each control sets out in the wave back; one that joins later goes with the next one behind it,
    // kept only once it shows: at first it is still unseen and not yet in its place.
    property var starts: new Map()
    readonly property real stepLength: Tokens.durationModerate > 0 ? Tokens.durationGreet / Tokens.durationModerate : 0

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

    // Brings what `shown` asks for.
    function swap() {
        if (toDisplay === shown)
            return;
        if (leaf.running && peek.phase < Geometry.peekOutShare)
            turnRound();
        else
            startChange();
    }

    function startChange() {
        leftAt = peek.phase;
        foundControls = new Map(replaces.map(control => [control, stand(control)]));
        foundDisplay = stand(display);
        toDisplay = shown;
        if (toDisplay)
            content.show(info, false);
        else
            starts = new Map(replaces.filter(control => control.visible).map((control, step) => [control, step * stepLength]));
        turned = false;
        peek.phase = 0;
        follow();
        run(leaf.length);
    }

    function turnRound() {
        turned = !turned;
        toDisplay = shown;
        takeInfo();
        run(turned ? 0 : leaf.length);
    }

    // Back at the start: the change before goes on from where this one had cut it short.
    function goOnWithTheOneBefore() {
        turned = false;
        peek.phase = leftAt;
        run(leaf.length);
    }

    function run(end: real) {
        leaf.stop();
        leaf.from = peek.phase;
        leaf.to = end;
        leaf.duration = Math.abs(end - peek.phase) * Tokens.durationModerate;
        leaf.start();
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

    function comingBack(control: AppBarButton, wavePhase: real): var {
        const start = starts.get(control) ?? startOfNext(control);
        if (control.visible)
            starts.set(control, start);
        return rising(wavePhase - start);
    }

    function startOfNext(control: AppBarButton): real {
        const next = replaces.slice(replaces.indexOf(control) + 1).find(other => starts.has(other));
        return next ? starts.get(next) : lastStart();
    }

    function lastStart(): real {
        return Math.max(0, ...starts.values());
    }

    // One that joined since the change began stands where the wave before had brought it.
    function found(control: AppBarButton): var {
        return foundControls.get(control) ?? comingBack(control, leftAt);
    }

    function follow() {
        const displayRises = toDisplay !== turned;
        Object.assign(display, displayRises ? rising(peek.phase) : leaving(foundDisplay));
        for (const control of replaces)
            Object.assign(control, displayRises ? leaving(found(control)) : comingBack(control, peek.phase));
    }

    // On its way out the display is a picture of what stood there.
    function takeInfo() {
        if (toDisplay)
            content.show(info, standing > 0);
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

        onPhaseChanged: display.follow()
    }

    Timer {
        id: hold

        objectName: "hold"
        interval: Tokens.durationLevel

        onTriggered: display.shown = false
    }

    NumberAnimation {
        id: leaf

        readonly property real length: display.toDisplay ? 1 : 1 + display.lastStart()

        objectName: "leaf"
        target: peek
        property: "phase"

        onFinished: {
            if (display.turned)
                display.goOnWithTheOneBefore();
        }
    }

    // A press on one of the controls, unseen or not, wants the unit; so does the focus on its way to one, for its ring.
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

            function onActiveFocusChanged() {
                if (modelData.activeFocus)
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
