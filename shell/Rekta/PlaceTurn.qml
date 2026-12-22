pragma ComponentBehavior: Bound

import QtQuick

// The place change (motion.md, "Place change"; rekta.js turn): the parts of the place you leave swing away toward the
// viewer around the leading edge of the box that clips them, light ones first and the pressed tile last. When the last
// is three quarters through, the next place shows and its parts swing in from the other side, each let go in the frame
// it lands. Back runs the other way round. A place called up rises instead: no part swings, each rises and fades in, the
// title ahead of the rest. A navigation back while a turn runs turns it round: each part goes on from where it stands,
// at once, in the share of its time that is left of its way (TurnRound). One to somewhere else finishes that turn
// first: none is refused.
//
// A part is a tile, a control, a line of text, anything that paints, or an item that says so with `turnsWhole`; a
// plain layout box or a scroller lets its children turn one by one. The turn shows and hides the places it is given.
QtObject {
    id: turner

    readonly property bool running: clock.running
    // Milliseconds since the turn began; the clock advances it each frame. While `paused`, setting it shows any moment
    // of the turn.
    property real elapsed: 0
    property bool paused: false
    // While set, a landed part stays held and the place leaving does not hand over, so a paused turn may be set back to
    // any earlier moment, as a finger takes it.
    property bool keepsLanded: false
    // The plans (Turnstile.plan) of the place leaving and of the one arriving; each turn's `part.item` is its item.
    property var leavingTurns: []
    property var arrivingTurns: []

    // The running turn.
    property Item leavingPlace: null
    property Item arrivingPlace: null
    property bool back: false
    // Its pace against Rekta's place change: every part's start and time is its token's times this.
    property real tempo: 1
    // The place arriving rises (Turnstile.risePlan) with `risingTitle` ahead of the rest, instead of turning in.
    property bool rises: false
    property Item risingTitle: null
    property Tile pressedTile: null
    property real handOverAt: 0
    property bool handedOver: false
    property var turning: []
    // Where the parts of a turn that is turned round stood, by item: {angle, lift, fade}; empty for any other turn.
    property var stood: new Map()

    readonly property FrameAnimation clock: FrameAnimation {
        paused: turner.paused
        onTriggered: turner.elapsed = turner.clock.elapsedTime * 1000
    }

    // One part turning: a rotation about its clipping box's edge, or a rising part's lift, and its opacity, all following
    // the turn's clock through Qt's own curves. Before it starts it waits in its first pose.
    property Component partTurn: Component {
        QtObject {
            id: part

            required property var turn
            required property bool leaving
            readonly property Item item: turn.part.item
            readonly property bool pressed: item === turner.pressedTile
            // Where it stood as its turn was turned round, else undefined.
            readonly property var from: turn.stood
            readonly property bool rising: turn.rises === true
            readonly property var curve: rising ? Tokens.easeLanding : leaving ? Tokens.easeTurnOut : Tokens.easeTurnIn
            // Forward, a leaving part swings its far side toward the viewer; back mirrors both turns.
            readonly property real direction: turner.back ? 1 : -1
            readonly property real fromAngle: from?.angle ?? (leaving || rising ? 0 : -direction * Tokens.turnstileInAngle)
            readonly property real toAngle: leaving ? direction * Tokens.turnstileOutAngle : 0
            // Turned round, a rising part keeps the way it still had to rise as it turns away.
            readonly property real fromLift: from?.lift ?? (rising ? Tokens.arriveDistance : 0)
            readonly property real toLift: leaving ? fromLift : 0
            readonly property real fromFade: from?.fade ?? (leaving ? 1 : 0)
            // How much of its way it has gone, on its curve.
            property real way: 0
            readonly property real progress: Math.min(1, Math.max(0, (turner.elapsed - turn.at) / turn.duration))
            readonly property bool started: turner.elapsed >= turn.at
            readonly property real angle: fromAngle + (toAngle - fromAngle) * way
            readonly property real lift: fromLift + (toLift - fromLift) * way
            property real fade: fromFade
            property bool holding: true

            property Component rotation: Component {
                Rotation {
                    axis: part.turn.axis
                    origin.x: part.turn.originX
                    origin.y: part.turn.originY
                    distanceToPlane: part.turn.perspective
                    angle: part.angle
                }
            }
            property Component rise: Component {
                Translate {
                    y: part.lift
                }
            }
            // The transforms it carries, added to its item when its turn is planned and taken off when it is let go.
            property var transforms: []

            // A fading part fades as one, as CSS opacity does: drawn into a layer only while it is see-through.
            property Binding opacityHeld: Binding {
                target: part.item
                property: "opacity"
                value: part.fade
                when: part.holding
            }
            property Binding layerHeld: Binding {
                target: part.item
                property: "layer.enabled"
                value: part.fade > 0 && part.fade < 1
                when: part.holding
            }
            property Binding layerSmooth: Binding {
                target: part.item
                property: "layer.smooth"
                value: true
                when: part.holding
            }
            property Binding tileTurning: Binding {
                target: part.item as Tile
                property: "turning"
                value: true
                when: part.holding
            }

            property AnimationController motion: AnimationController {
                progress: part.progress
                animation: NumberAnimation {
                    target: part
                    property: "way"
                    from: 0
                    to: 1
                    duration: part.turn.duration
                    easing.type: Easing.Bezier
                    easing.bezierCurve: part.curve
                }
            }

            // Leaving, whole for the first share of its time, then fading; arriving, whole after its first share; a rising
            // part fades over its own time from its start, and one turned round half clear over all of its time. A controller
            // of its own rather than a pause before it: a turn a finger sets back into that pause would leave the fade where
            // it was.
            readonly property real fadeShare: part.leaving ? 1 - Tokens.turnOutWhole : Tokens.turnInWhole
            readonly property bool fadesOn: part.from !== undefined && part.fromFade < 1
            readonly property real fadeTime: part.fadesOn ? part.turn.duration : part.rising ? part.turn.fade : part.fadeShare * part.turn.duration
            readonly property real fadeStart: part.fadesOn || part.rising ? part.turn.at : part.turn.at + (part.leaving ? Tokens.turnOutWhole : 0) * part.turn.duration
            property AnimationController fading: AnimationController {
                progress: Math.min(1, Math.max(0, (turner.elapsed - part.fadeStart) / part.fadeTime))
                animation: NumberAnimation {
                    target: part
                    property: "fade"
                    from: part.fromFade
                    to: part.leaving ? 0 : 1
                    duration: part.fadeTime
                    easing.type: Easing.Bezier
                    easing.bezierCurve: part.curve
                }
            }

            // The pressed tile turns from its pressed pose: its press lets go along the turn. Driven only once it
            // starts, so the press stays where it is until then.
            property NumberAnimation pressRelease: NumberAnimation {
                target: part.pressed ? part.item : null
                property: "sink"
                from: 1
                to: 0
                duration: part.turn.duration
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeTurnOut
            }
            property AnimationController pressMotion: AnimationController {
                progress: part.progress
                animation: part.pressed && part.started ? part.pressRelease : null
            }

            // A part may be gone before it is let go: its place's model made its items anew during the turn.
            function letGo() {
                holding = false;
                if (item)
                    item.transform = Array.from(item.transform).filter(transform => !transforms.includes(transform));
            }

            Component.onCompleted: {
                const turns = fromAngle !== 0 || toAngle !== 0;
                const lifts = fromLift !== 0;
                transforms = [turns ? rotation.createObject(part) : null, lifts ? rise.createObject(part) : null].filter(transform => transform !== null);
                item.transform = Array.from(item.transform).concat(transforms);
            }
        }
    }

    // Over the place leaving, from the turn's start to its hand-over: its parts take no pointer press and no hover, as
    // rekta.css gives them `pointer-events: none` (:1449), the parts not yet started too. A handler that grabs on press
    // stops the press for touch and mouse alike, a blocking HoverHandler the hover and the hand cursor; keys, the wheel
    // and the mouse's back and forward buttons pass. The pressed tile keeps its tint itself (Tile.keepPressed, rekta.js:633).
    // ponytail: a press that began before the turn still acts on release during it; upgrade: cancel the presses on the
    // parts when their turn starts, keeping the Start's swipe grabs.
    property Component pressBlocker: Component {
        Item {
            anchors.fill: parent

            TapHandler {
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
            }
            HoverHandler {
                blocking: true
            }
        }
    }
    property Item blocker: null

    signal landed

    // Turns from one place to the next; either may be null (nothing to leave, nothing to arrive at). `options.back`
    // runs it the other way round; `options.pressed` is the tile that opened the next place; `options.tempo` is its
    // pace, Rekta's when not given; `options.rise` has the place arriving rise instead of turn in, `options.title` being the
    // item of its part that goes ahead of the others.
    function go(from: Item, to: Item, options: var) {
        const calledBack = clock.running && !handedOver && to !== null && to === leavingPlace;
        const sentBack = clock.running && handedOver && from !== null && from === arrivingPlace;
        const stands = calledBack || sentBack ? standing() : new Map();
        finish();
        stood = stands;
        // The place that was to come has not shown yet: nothing of it leaves.
        if (calledBack && from) {
            from.visible = false;
            from = null;
        }
        // A place still building in leaves from its end state: the turn wins over the arrival.
        if (from)
            markArrival(from, "");
        leavingPlace = from;
        arrivingPlace = to;
        back = options?.back === true;
        tempo = options?.tempo ?? 1;
        rises = options?.rise === true;
        risingTitle = options?.title ?? null;
        keepsLanded = false;
        if (to)
            to.visible = false;
        if (Tokens.reducedMotion) {
            handOver();
            land();
            return;
        }
        elapsed = 0;
        leave(back ? null : options?.pressed ?? null);
        clock.reset();
        clock.start();
        step();
    }

    // Ends a running turn in its end state.
    function finish() {
        if (!clock.running)
            return;
        clock.stop();
        if (!handedOver)
            handOver();
        letAllGo();
        land();
    }

    // Ends a turn held before its hand-over as if it had not run: every part back at rest, the place leaving still shown.
    function drop() {
        clock.stop();
        letAllGo();
        land();
    }

    // Where each part that turns stands now, by item, and what it turns about.
    function standing(): var {
        return new Map(turning.filter(part => part.item).map(part => [part.item, {
                    angle: part.angle,
                    lift: part.lift,
                    fade: part.fade,
                    about: {
                        axis: part.turn.axis,
                        originX: part.turn.originX,
                        originY: part.turn.originY,
                        perspective: part.turn.perspective
                    }
                }]));
    }

    // Turns that go on from where their parts stood: at once from `from`, each in the share of its time that is left of
    // its way.
    function goingOn(turns: var, from: real, leaving: bool): var {
        for (const turn of turns) {
            const pose = stood.get(turn.part.item);
            if (!pose)
                continue;
            const away = Math.max(1 - pose.fade, Math.abs(pose.lift) / Tokens.arriveDistance, Math.abs(pose.angle) / (leaving ? Tokens.turnstileInAngle : Tokens.turnstileOutAngle));
            turn.stood = pose;
            // A part that rises names nothing to turn about, but has the rest of its angle to go.
            if (turn.rises)
                Object.assign(turn, pose.about);
            turn.at = from;
            turn.duration = TurnRound.timeFor(turn.duration, leaving ? 1 - away : away);
        }
        return turns;
    }

    function leave(pressed: Tile) {
        const parts = leavingPlace ? partsOf(leavingPlace) : [];
        const pressedPart = parts.find(part => part.item === pressed);
        const turns = goingOn(plan(parts.filter(part => part !== pressedPart), Tokens.durationShort, 0), 0, true);
        // The pressed tile still sinks for the press's own time, whatever the tempo.
        if (pressedPart) {
            pressedTile = pressed;
            turns.push(Turnstile.pressedTurn(pressedPart, tempo * Tokens.durationShort, turns, pressed.keepPressed()));
        }
        if (leavingPlace)
            blocker = pressBlocker.createObject(leavingPlace);
        leavingTurns = turns;
        arrivingTurns = [];
        handOverAt = Turnstile.nextPlaceAt(turns);
        turning = turns.map(turn => partTurn.createObject(turner, {
                turn: turn,
                leaving: true
            }));
    }

    function step() {
        if (!clock.running)
            return;
        if (!handedOver && elapsed >= handOverAt && !keepsLanded)
            handOver();
        if (!handedOver || keepsLanded)
            return;
        // Each arriving part is let go in the frame it lands; a late frame may be past several landings at once.
        const landing = turning.filter(part => elapsed >= part.turn.at + part.turn.duration);
        for (const part of landing)
            release(part);
        if (turning.length === 0)
            land();
    }

    onElapsedChanged: step()

    // The place leaving goes, and the next one shows with its parts in their first pose.
    function handOver() {
        if (leavingPlace)
            leavingPlace.visible = false;
        letAllGo();
        if (pressedTile)
            pressedTile.kept = false;
        pressedTile = null;
        handedOver = true;
        if (!arrivingPlace)
            return;
        // Its parts turning in is its build-in; a place gone back to comes back as it was left.
        // ponytail: "turned" holds until the place leaves; the arrival window that ends it (rekta.js arrive()) comes
        // with a place's first arrival.
        markArrival(arrivingPlace, back ? "" : "turned");
        arrivingPlace.visible = true;
        if (!clock.running)
            return;
        arrivingTurns = goingOn(rises ? risePlan(partsOf(arrivingPlace), handOverAt) : plan(partsOf(arrivingPlace), Tokens.durationModerate, handOverAt), handOverAt, false);
        turning = arrivingTurns.map(turn => partTurn.createObject(turner, {
                turn: turn,
                leaving: false
            }));
    }

    // Turnstile.plan at the turn's tempo.
    function plan(parts: var, duration: real, from: real): var {
        return atTempo(Turnstile.plan(parts, duration, from), from);
    }

    // Turnstile.risePlan at the turn's tempo; the way a part rises is the same at any tempo.
    function risePlan(parts: var, from: real): var {
        const title = parts.find(part => part.item === risingTitle) ?? null;
        return atTempo(Turnstile.risePlan(parts, title, from, arrivingPlace.LayoutMirroring.enabled), from);
    }

    // Each start after `from`, and each part's time and fade, scaled alike.
    function atTempo(turns: var, from: real): var {
        for (const turn of turns) {
            turn.at = from + tempo * (turn.at - from);
            turn.duration *= tempo;
            if (turn.rises)
                turn.fade *= tempo;
        }
        return turns;
    }

    function release(part: var) {
        part.letGo();
        part.destroy();
        turning = turning.filter(other => other !== part);
    }

    function letAllGo() {
        // Hidden at once: destroy() is deferred, and a blocker still standing would take presses and be counted as a part.
        if (blocker)
            blocker.visible = false;
        blocker?.destroy();
        blocker = null;
        for (const part of turning) {
            part.letGo();
            part.destroy();
        }
        turning = [];
    }

    function land() {
        clock.stop();
        handedOver = false;
        leavingPlace = null;
        arrivingPlace = null;
        landed();
    }

    // Sets how the tiles in a place arrive (Tile.arrival), as rekta.js sets data-rk-arriving on the place.
    function markArrival(box: Item, arrival: string) {
        for (const child of box.children) {
            const tile = child as Tile;
            if (tile)
                tile.arrival = arrival;
            markArrival(child, arrival);
        }
    }

    // The parts in view: the units a place shows, its layout boxes opened up (rekta.js turnUnits()).
    function partsOf(place: Item): var {
        layOut(place);
        let root = place;
        while (root.parent)
            root = root.parent;
        const parts = [];
        collectParts(place, place, root, parts);
        return parts;
    }

    // A place just shown is laid out by its positioners only in the next frame's polish: its parts are measured where
    // they will rest, the innermost boxes first, as each one's size places it in the box around it. ensurePolished lays
    // a box out again even with no polish pending, so hidden boxes are left alone.
    function layOut(item: Item) {
        if (!item.visible)
            return;
        for (const child of item.children)
            layOut(child);
        polishAtOnce(item);
    }

    // Rows a positioner got before its place showed take their places at once: turning in is their arrival, and the
    // positioner's own `add` and `move` would show them before their turn and have them measured on their way.
    function polishAtOnce(item: var) {
        const transitions = [item.add, item.move].filter(transition => transition?.enabled === true);
        for (const transition of transitions)
            transition.enabled = false;
        item.ensurePolished();
        for (const transition of transitions)
            transition.enabled = true;
    }

    function collectParts(box: Item, place: Item, root: Item, parts: var) {
        for (const child of box.children) {
            if (!inView(child, root))
                continue;
            if (turnsWhole(child))
                parts.push(partOf(child, place));
            else
                collectParts(child, place, root, parts);
        }
    }

    function inView(item: Item, root: Item): bool {
        if (!item.visible || item.width <= 0 || item.height <= 0)
            return false;
        const box = item.mapToItem(null, 0, 0, item.width, item.height);
        return box.x + box.width > 0 && box.y + box.height > 0 && box.x < root.width && box.y < root.height;
    }

    // A part turns as one when it says so, shows text, takes the focus (a control), paints a fill or a line of its own,
    // or holds nothing (rekta.js turnsWhole()). A mouse area is input, not something shown.
    function turnsWhole(item: var): bool {
        if (item.turnsWhole !== undefined)
            return item.turnsWhole;
        if ((item as Text) || (item as TextInput) || (item as TextEdit) || item.activeFocusOnTab)
            return true;
        const box = item as Rectangle;
        if (box && (box.color.a > 0 || box.border.width > 0))
            return true;
        return item.children.length === 0 && !(item as MouseArea);
    }

    // Where a part rests on the screen, without its own transform, and the box that clips it.
    function partOf(item: Item, place: Item): var {
        const at = item.parent.mapToItem(null, item.x, item.y);
        let clip = item.parent;
        while (clip !== place && !clip.clip)
            clip = clip.parent;
        const edge = clip.mapToItem(null, 0, 0);
        return {
            item: item,
            x: at.x,
            y: at.y,
            width: item.width,
            height: item.height,
            clip: {
                x: edge.x,
                y: edge.y,
                width: clip.width,
                height: clip.height
            }
        };
    }
}
