pragma ComponentBehavior: Bound

import QtQuick

// The place change (motion.md, "Go"; rekta.js turn): the parts of the place you leave go arrive-distance towards the
// leading edge and fade, all at once over duration-quick, only the pressed tile a wave later, once it has sunk. When the
// last has gone the next place shows, and its parts come from the other side, over duration-long and whole after
// duration-short, in waves duration-greet apart, each let go in the frame it lands. Back runs the other way round, and
// right to left mirrors both. Whatever sends a place away or calls it back while a turn runs turns it round: each part
// goes on from where it stands, at once, in the share of its time that is left of its way (TurnRound). A navigation to
// somewhere else finishes that turn first: none is refused.
//
// A place called up names its own ways, `arrives` and `leaves` (motion.md, "A place called up").
//
// A place may name its parts in waves from front to back, best whole sections rather than their tiles, so few things move
// and few layers fade. Of any other place the parts in view move, section by section (sectionWaves). Such a part is a
// tile, a control, a line of text, anything that paints, or an item that says so with `turnsWhole`; a plain layout box or
// a scroller lets its children go one by one. The turn shows and hides the places it is given.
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
    // The places stand right to left, so going on leads to the right.
    property bool mirrored: false
    // The plans of the place leaving and of the one arriving, [{part: {item}, at, duration, fade, glide, stood}]: when a
    // part starts, how long it moves and fades, the way it goes, and where it stood if it was turned round.
    property var leavingTurns: []
    property var arrivingTurns: []

    // The running turn.
    property Item leavingPlace: null
    property Item arrivingPlace: null
    property bool back: false
    // Gives a place's items in waves, [[item]], those out of view too.
    property var waves: sectionWaves
    property vector2d arrives
    property vector2d leaves
    property Tile pressedTile: null
    property real handOverAt: 0
    property bool handedOver: false
    property var turning: []
    // Where the parts of a turn that is turned round stood, by item: {shift, fade}; empty for any other turn.
    property var stood: new Map()

    readonly property FrameAnimation clock: FrameAnimation {
        paused: turner.paused
        onTriggered: turner.elapsed = turner.clock.elapsedTime * 1000
    }

    // One part on its way: a shift and its opacity, both following the turn's clock through Qt's own curves. Before it
    // starts it waits in its first pose.
    property Component partTurn: Component {
        QtObject {
            id: part

            required property var turn
            required property bool leaving
            readonly property Item item: turn.part.item
            readonly property bool pressed: item === turner.pressedTile
            // Where it stood as its turn was turned round, else undefined.
            readonly property var from: turn.stood
            readonly property vector2d glide: turn.glide
            readonly property var curve: leaving ? Tokens.easeOut : Tokens.easeLanding
            readonly property vector2d fromShift: from?.shift ?? (leaving ? Qt.vector2d(0, 0) : glide)
            readonly property vector2d toShift: leaving ? Qt.vector2d(turner.farther(fromShift.x, glide.x), turner.farther(fromShift.y, glide.y)) : Qt.vector2d(0, 0)
            readonly property real fromFade: from?.fade ?? (leaving ? 1 : 0)
            // How much of its way it has gone, on its curve.
            property real way: 0
            readonly property real progress: Math.min(1, Math.max(0, (turner.elapsed - turn.at) / turn.duration))
            readonly property bool started: turner.elapsed >= turn.at
            readonly property vector2d shift: fromShift.plus(toShift.minus(fromShift).times(way))
            property real fade: fromFade
            property bool holding: true

            property var tiles: []
            // Added to its item when its turn is planned and taken off when it is let go.
            readonly property Translate carried: Translate {
                x: part.shift.x
                y: part.shift.y
            }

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

            // A controller of its own rather than one for both: the fade is whole long before the part rests.
            property AnimationController fading: AnimationController {
                progress: Math.min(1, Math.max(0, (turner.elapsed - part.turn.at) / part.turn.fade))
                animation: NumberAnimation {
                    target: part
                    property: "fade"
                    from: part.fromFade
                    to: part.leaving ? 0 : 1
                    duration: part.turn.fade
                    easing.type: Easing.Bezier
                    easing.bezierCurve: part.curve
                }
            }

            // The pressed tile leaves out of its pressed pose: its press lets go on the way. Driven only once it starts,
            // so the press stays where it is until then.
            property NumberAnimation pressRelease: NumberAnimation {
                target: part.pressed ? part.item : null
                property: "sink"
                from: 1
                to: 0
                duration: part.turn.duration
                easing.type: Easing.Bezier
                easing.bezierCurve: part.curve
            }
            property AnimationController pressMotion: AnimationController {
                progress: part.progress
                animation: part.pressed && part.started ? part.pressRelease : null
            }

            // A part may be gone before it is let go: its place's model made its items anew during the turn.
            function letGo() {
                holding = false;
                markTiles(false);
                if (item)
                    item.transform = Array.from(item.transform).filter(transform => transform !== carried);
            }

            // A tile of the part may be gone by then, as its place's model may drop it during the turn.
            function markTiles(turning: bool) {
                for (const tile of tiles.filter(tile => (tile as Tile) !== null))
                    tile.turning = turning;
            }

            Component.onCompleted: {
                tiles = turner.tilesIn(item);
                markTiles(true);
                item.transform = Array.from(item.transform).concat(carried);
            }
        }
    }

    // Over the place leaving, from the turn's start to its hand-over: its parts take no pointer press and no hover, as
    // rekta.css gives them `pointer-events: none` (:1517), the parts not yet started too. A handler that grabs on press
    // stops the press for touch and mouse alike, a blocking HoverHandler the hover and the hand cursor; keys, the wheel
    // and the mouse's back and forward buttons pass. The pressed tile keeps its tint itself (Tile.keepPressed, rekta.js:570).
    // It reaches as far beside the place as its parts glide, to both sides: parts turned round stand on the other one.
    // ponytail: a press that began before the turn still acts on release during it; upgrade: cancel the presses on the
    // parts when their turn starts, keeping the Start's swipe grabs.
    property Component pressBlocker: Component {
        Item {
            anchors.fill: parent
            anchors.leftMargin: -Math.abs(turner.leaves.x)
            anchors.rightMargin: -Math.abs(turner.leaves.x)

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
    // runs it the other way round; `options.pressed` is the tile that opened the next place; `options.waves` names the
    // parts of both places in waves (`waves`). A place called up arrives along `options.arrives` and leaves along
    // `options.leaves`; without them a place goes sideways.
    function go(from: Item, to: Item, options: var) {
        const calledBack = clock.running && !handedOver && to !== null && to === leavingPlace;
        const stands = clock.running ? standing() : new Map();
        // What holds both places goes before the next one has shown: it goes with the one that still shows.
        if (clock.running && !handedOver && leavingPlace && to === null && isIn(leavingPlace, from))
            drop();
        else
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
        waves = options?.waves ?? sectionWaves;
        const onward = back === mirrored ? -Tokens.arriveDistance : Tokens.arriveDistance;
        leaves = options?.leaves ?? Qt.vector2d(onward, 0);
        arrives = options?.arrives ?? Qt.vector2d(-onward, 0);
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

    // Ends a turn before its hand-over as if it had not run: every part back at rest, the place leaving still shown.
    function drop() {
        clock.stop();
        letAllGo();
        land();
    }

    // Where each part that turns stands now, by item.
    function standing(): var {
        return new Map(turning.filter(part => part.item).map(part => [part.item, {
                    // A copy: the property itself would go on with its part.
                    shift: Qt.vector2d(part.shift.x, part.shift.y),
                    fade: part.fade
                }]));
    }

    function leave(pressed: Tile) {
        leavingTurns = leavingPlace ? glideOut(pressed) : [];
        if (leavingPlace)
            blocker = pressBlocker.createObject(leavingPlace);
        arrivingTurns = [];
        handOverAt = endOf(leavingTurns);
        turning = partsTurning(leavingTurns, true);
    }

    function partsTurning(turns: var, leaving: bool): var {
        return turns.map(turn => partTurn.createObject(turner, {
                turn: turn,
                leaving: leaving
            }));
    }

    // Every item at once; the one that holds the pressed tile lets its parts go one by one, so that the tile can stay on.
    function glideOut(pressed: Tile): var {
        const items = [].concat(...wavesOf(leavingPlace));
        const around = pressed ? items.find(item => isIn(pressed, item)) : undefined;
        const pieces = [].concat(...items.map(item => item === around && item !== pressed ? partsWithin(item) : [item]));
        if (!pieces.includes(pressed))
            return items.map(item => glideAway(item, 0));
        pressedTile = pressed;
        return pieces.filter(item => item !== pressed).map(item => glideAway(item, 0)).concat(glideAway(pressed, Math.max(Tokens.durationGreet, pressed.keepPressed())));
    }

    function glideAway(item: Item, at: real): var {
        const pose = poseOf(item);
        const time = pose ? TurnRound.timeFor(Tokens.durationQuick, pose.fade) : Tokens.durationQuick;
        return {
            part: { item },
            at: at,
            duration: time,
            fade: time,
            glide: leaves,
            stood: pose
        };
    }

    // A place called back while its parts leave turns round as one: none waits for its wave.
    function glideIn(from: real): var {
        const arriving = wavesOf(arrivingPlace);
        const calledBack = arriving.some(wave => wave.some(item => poseOf(item) !== undefined));
        const starts = arriving.map((wave, k) => calledBack ? from : from + k * Tokens.durationGreet);
        return [].concat(...arriving.map((wave, k) => wave.map(item => glideHere(item, starts[k]))));
    }

    function glideHere(item: Item, at: real): var {
        const pose = poseOf(item);
        const shows = pose !== undefined && pose.fade > 0;
        const away = shows ? Math.max(1 - pose.fade, pose.shift.length() / arrives.length()) : 1;
        return {
            part: { item },
            at: at,
            duration: shows ? TurnRound.timeFor(Tokens.durationLong, away) : Tokens.durationLong,
            fade: shows ? TurnRound.timeFor(Tokens.durationShort, 1 - pose.fade) : Tokens.durationShort,
            glide: arrives,
            stood: shows ? pose : undefined
        };
    }

    // Where `item` stood, by itself or as part of something larger.
    function poseOf(item: Item): var {
        for (let at = item; at; at = at.parent) {
            if (stood.has(at))
                return stood.get(at);
        }
        return undefined;
    }

    // A part on its way goes on along `way`, never back: to its end, or no farther than it stands past that.
    function farther(stands: real, way: real): real {
        return way === 0 || stands * way > way * way ? stands : way;
    }

    function endOf(turns: var): real {
        return Math.max(0, ...turns.map(turn => turn.at + turn.duration));
    }

    // The waves of `place` with what is in view of them.
    function wavesOf(place: Item): var {
        layOut(place);
        return waves(place).map(wave => [].concat(...wave.filter(item => shows(item)).map(item => piecesOf(item))));
    }

    // A press takes a section apart: turned round, each of its pieces goes on from where it stood.
    function piecesOf(item: Item): var {
        const pieces = [...stood.keys()].filter(other => isIn(other, item));
        return pieces.length > 0 ? pieces : [item];
    }

    function isIn(item: Item, box: Item): bool {
        for (let at = item; at; at = at.parent) {
            if (at === box)
                return true;
        }
        return false;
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
        // Its parts coming in is its build-in; a place gone back to comes back as it was left.
        // ponytail: "turned" holds until the place leaves; the arrival window that ends it (rekta.js arrive()) comes
        // with a place's first arrival.
        markArrival(arrivingPlace, back ? "" : "turned");
        arrivingPlace.visible = true;
        if (!clock.running)
            return;
        arrivingTurns = glideIn(handOverAt);
        turning = partsTurning(arrivingTurns, false);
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

    function tilesIn(item: Item): var {
        return (item as Tile) ? [item] : [].concat(...Array.from(item.children).map(child => tilesIn(child)));
    }

    // The parts in view, [{item}]: the units a place shows, its layout boxes opened up (rekta.js partsIn()).
    function partsOf(place: Item): var {
        layOut(place);
        return partsWithin(place).map(item => ({ item }));
    }

    function partsWithin(box: Item): var {
        const parts = [];
        collectParts(box, rootOf(box), parts);
        return parts;
    }

    // The parts in view of a place that names none, in waves: its title goes with the first section, and a heading
    // begins the next.
    function sectionWaves(place: Item): var {
        const sections = [[]];
        for (const item of partsWithin(place)) {
            const last = sections[sections.length - 1];
            if ((item as GroupHeading) && last.some(other => !(other as Title) && !(other as Pivot)))
                sections.push([item]);
            else
                last.push(item);
        }
        return inWaves(sections);
    }

    // The sections in view, [[item]], one by one from the front to the back, the fourth with all that follow.
    function inWaves(sections: var): var {
        const all = Array.from({
            length: Geometry.greetSteps + 1
        }, () => []);
        const inSight = sections.filter(section => section.some(item => shows(item)));
        inSight.forEach((section, k) => all[Math.min(k, Geometry.greetSteps)].push(...section));
        return all;
    }

    function rootOf(item: Item): Item {
        let root = item;
        while (root.parent)
            root = root.parent;
        return root;
    }

    function shows(item: Item): bool {
        return inView(item, rootOf(item));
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

    // Rows a positioner got before its place showed take their places at once: coming in is their arrival, and the
    // positioner's own `add` and `move` would show them before their turn and have them measured on their way.
    function polishAtOnce(item: var) {
        const transitions = [item.add, item.move].filter(transition => transition?.enabled === true);
        for (const transition of transitions)
            transition.enabled = false;
        item.ensurePolished();
        for (const transition of transitions)
            transition.enabled = true;
    }

    function collectParts(box: Item, root: Item, parts: var) {
        for (const child of box.children) {
            if (!inView(child, root))
                continue;
            if (turnsWhole(child))
                parts.push(child);
            else
                collectParts(child, root, parts);
        }
    }

    function inView(item: Item, root: Item): bool {
        if (!item.visible || item.width <= 0 || item.height <= 0)
            return false;
        const box = item.mapToItem(null, 0, 0, item.width, item.height);
        return box.x + box.width > 0 && box.y + box.height > 0 && box.x < root.width && box.y < root.height;
    }

    // A part turns as one when it says so, shows text, takes the focus (a control), paints a fill or a line of its own,
    // or holds nothing (rekta.js goesWhole()). A mouse area is input, not something shown.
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
}
