pragma ComponentBehavior: Bound

import QtQuick
import "WheelLatch.js" as WheelLatch

// What answers while someone scrolls `view` (motion.md "Scrolling"; rekta.js elastic(), :5439–5601): the gaps between its
// items stretch with the speed, more the farther they are from the middle of the view, and at its end the content gives.
// The position itself is set at once; the answer lies over it as a shift of each item near the view, taken away at rest,
// when nothing runs. A focus ring, a press and the pointer stay with the picture, as on the web (behaviour.md "elastic(root)").
//
// What scrolls by itself under a hand (a finger, a touchpad, a wheel) is heard from `view`; a host that sets the position
// for the user says so with answer(). A jump, a restored position and a glide say nothing. Under reduced motion there is
// no answer.
Item {
    id: elastic

    required property Flickable view
    // The box whose children move apart in a view that scrolls sideways.
    property Item parts: view.contentItem
    // False where the host hears the wheel and answers for the view.
    property bool hearsWheel: true
    readonly property bool sideways: view.flickableDirection === Flickable.HorizontalFlick
    readonly property alias running: frames.running
    // A finger may pull the view past its end, which says how far. A wheel may not: Qt would stand still for a moment as it
    // turns back.
    readonly property int bounds: motion.wheeled || !scrolls ? Flickable.StopAtBounds : Flickable.DragOverBounds
    readonly property int stop: scrolls ? Flickable.StopAtBounds : Flickable.FollowBoundsBehavior
    readonly property real position: sideways ? view.contentX : view.contentY
    readonly property real size: sideways ? view.width : view.height
    readonly property bool scrolls: (sideways ? view.contentWidth : view.contentHeight) > size + 1
    readonly property real overshoot: sideways ? view.horizontalOvershoot : view.verticalOvershoot

    // Someone scrolled: `moved` is how far the view went, `asked` how far it was sent. Standing still at its end it gives.
    function answer(moved: real, asked: real) {
        const pastEnd = moved === 0 && asked !== 0 && atEnd(asked > 0) ? asked : 0;
        if (!scrolls || Tokens.durationShort === 0 || (moved === 0 && pastEnd === 0))
            return;
        motion.travelled += Math.abs(moved);
        motion.over += pastEnd;
        motion.quiet = 0;
        frames.start();
    }

    // A key led to `item`, which shows whole at rest: it stays whole while the answer lasts.
    function lead(item: Item) {
        if (frames.running)
            motion.led = itemAt(item, 0);
    }

    // Every item back where it lies, at once: for a host about to measure where they are.
    function rest() {
        frames.stop();
        for (const item of motion.items)
            letGo(item);
        motion.items = [];
        motion.led = null;
        motion.stale = true;
        motion.travelled = motion.gap = motion.over = motion.give = 0;
    }

    // One frame of `dt` ms: the gap and the give follow the hand with the settle time, and are done when both are gone.
    function step(dt: real) {
        const near = 1 - Math.exp(-dt / Tokens.scrollSettle);
        const speed = motion.travelled / dt;
        const give = Math.sign(motion.over) * Tokens.scrollGive * (1 - Math.exp(-Math.abs(motion.over) / Tokens.scrollSettle));
        motion.gap += (Math.min(1, speed / Tokens.scrollSpeed) * Tokens.scrollGap - motion.gap) * near;
        motion.give += (give - motion.give) * near;
        motion.over *= 1 - near;
        motion.travelled = 0;
        motion.quiet += dt;
        if (motion.quiet > Tokens.scrollSettle && motion.gap < Geometry.scrollRestShift && Math.abs(motion.give) < Geometry.scrollRestShift)
            rest();
        else
            layShifts();
    }

    // Runs every frame, so it leaves nothing for the garbage collector: no iterator, no closure.
    function layShifts() {
        if (motion.stale)
            measure();
        const items = motion.items;
        const middle = position + size / 2;
        const reach = size / 2 + Tokens.scrollGive;
        const growth = motion.gap / motion.pitch;
        const led = ledOff(middle);
        const ledBy = ledShift(led, growth);
        for (let k = 0; k < items.length; k++) {
            const item = items[k];
            const off = item.middle - middle;
            if (Math.abs(off) - item.half <= reach)
                shift(item, (off - led) * growth + ledBy);
            else if (item.shift)
                shift(item, 0);
        }
    }

    // How far the item a key led to lies from the middle of the view; scrolled away from, it counts as at the edge it left by.
    // ponytail: a wheel turned on after a key keeps its gaps open from there until all rests; let it go bit by bit should that show.
    function ledOff(middle: real): real {
        return motion.led ? within(ledRoom(), motion.led.middle - middle) : 0;
    }

    // Its shift: that of its place, as far as it stays whole in the view. All others keep their gaps to it.
    function ledShift(off: real, growth: real): real {
        const by = off * growth - motion.give;
        return motion.led ? within(ledRoom(), off + by) - off : by;
    }

    function ledRoom(): real {
        return Math.max(0, size / 2 - motion.led.half);
    }

    function within(room: real, off: real): real {
        return Math.max(-room, Math.min(room, off));
    }

    // Items far from the view never get a shift of their own. An item may be gone since it was measured, and with it its
    // list of transforms.
    function shift(item: var, by: real) {
        if (!item.shift) {
            if (!item.target.transform)
                return;
            item.shift = shiftComponent.createObject(elastic) as Translate;
            item.target.transform = Array.from(item.target.transform).concat([item.shift]);
        }
        if (sideways)
            item.shift.x = by;
        else
            item.shift.y = by;
    }

    function letGo(item: var) {
        if (!item.shift)
            return;
        if (item.target.transform)
            item.target.transform = Array.from(item.target.transform).filter(transform => transform !== item.shift);
        item.shift.destroy();
        item.shift = null;
    }

    // Where each item's middle lies in the content at rest. The pitch is the farthest two neighbours' middles can lie
    // apart: all items share it, so no gap grows by more than the token and none closes, however unequal they are.
    function measure() {
        const shifted = new Map(motion.items.filter(item => item.shift).map(item => [item.target, item]));
        const items = shownItems();
        let longest = 0, apart = 0;
        items.forEach((item, k) => {
            item.shift = shifted.get(item.target)?.shift ?? null;
            shifted.delete(item.target);
            longest = Math.max(longest, item.half);
            if (k > 0)
                apart = Math.max(apart, Math.abs(item.middle - items[k - 1].middle) - item.half - items[k - 1].half);
        });
        shifted.forEach(letGo);
        motion.pitch = Math.max(1, 2 * longest + apart);
        motion.items = items;
        motion.stale = false;
    }

    // What moves apart: sideways the parts side by side; else every row and tile and whatever stands between them (a
    // heading), or an item would slide over it. A view without rows and tiles moves its blocks.
    function shownItems(): var {
        const items = [];
        if (sideways)
            shownIn(parts).forEach(part => items.push(itemAt(part, startIn(parts))));
        else if (!collectItems(view.contentItem, 0, items))
            return blocksOf(view.contentItem, 0);
        return items;
    }

    // Adds what moves apart in `box`, which starts at `start` in the content; false where it holds no row or tile, and then
    // it moves as one, like a view that scrolls by itself. Positions are added up, so no shift under way counts.
    function collectItems(box: Item, start: real, items: var): bool {
        let any = false;
        for (const child of shownIn(box)) {
            const single = child.turnsWhole === true;
            const before = items.length;
            const inner = !single && !child.clip && collectItems(child, start + child.y, items);
            any = any || single || inner;
            if (inner)
                continue;
            items.length = before;
            items.push(itemAt(child, start));
        }
        return any;
    }

    function blocksOf(box: Item, start: real): var {
        const blocks = shownIn(box);
        const only = blocks.length === 1 ? blocks[0] : null;
        if (only && !only.clip && shownIn(only).length > 0)
            return blocksOf(only, start + only.y);
        return blocks.map(block => itemAt(block, start));
    }

    function itemAt(target: Item, start: real): var {
        const half = (sideways ? target.width : target.height) / 2;
        return {
            target,
            half,
            middle: start + (sideways ? target.x : target.y) + half,
            shift: null
        };
    }

    // Where the content of a box that scrolls sideways starts.
    function startIn(box: Item): real {
        return box === view.contentItem ? 0 : box.x;
    }

    // What fades is drawn through a layer that Qt puts beside it and that takes its shift from it.
    function shownIn(box: Item): var {
        return Array.from(box.children).filter(child => child.visible && child.height > 0 && child.width > 0 && !(child instanceof ShaderEffectSource));
    }

    // Past its end a finger's pull counts by half in Qt.
    function pulled() {
        const out = overshoot - motion.pulled;
        motion.pulled = overshoot;
        answer(0, 2 * out);
    }

    function wheel(event: WheelEvent) {
        motion.wheeled = true;
        const e = WheelLatch.webEvent(event, Application.styleHints.wheelScrollLines, Geometry.wheelLinePixels, Qt.ControlModifier, Qt.ShiftModifier);
        const by = sideways ? e.dx : e.dy;
        if (hearsWheel && !e.ctrl)
            answer(0, by);
        if (!view.moving)
            Qt.callLater(wheelOver);
    }

    function wheelOver() {
        if (!view.moving)
            motion.wheeled = false;
    }

    function atEnd(forward: bool): bool {
        if (sideways)
            return forward ? view.atXEnd : view.atXBeginning;
        return forward ? view.atYEnd : view.atYBeginning;
    }

    parent: view
    onPositionChanged: {
        if (view.moving)
            answer(position - motion.position, 0);
        motion.position = position;
    }
    onOvershootChanged: pulled()
    onVisibleChanged: if (!visible)
        rest()

    QtObject {
        id: motion

        property var items: []
        // Where the item a key led to lies, if one did.
        property var led: null
        // The items or their places may be others than those measured.
        property bool stale: true
        // The view moves by a wheel, or is about to.
        property bool wheeled: false
        property real pitch: 1
        property real position: 0
        property real pulled: 0
        // How far someone scrolled since the last frame, and how far on at the end.
        property real travelled: 0
        property real over: 0
        // The time since, in ms.
        property real quiet: 0
        // The time of a frame whose shifts are still to be laid, in ms.
        property real due: 0
        // While a button or a finger is down and nothing scrolls, the rows stay where they show: one that settled away
        // from under it would lose the click.
        readonly property bool held: press.active && quiet > 0 && !elastic.view.dragging
        property real gap: 0
        property real give: 0
    }

    Component {
        id: shiftComponent

        Translate {}
    }

    Connections {
        function onContentWidthChanged() {
            motion.stale = true;
        }

        function onContentHeightChanged() {
            motion.stale = true;
        }

        function onMovingChanged() {
            elastic.wheelOver();
        }

        target: elastic.view
    }

    Connections {
        function onChildrenChanged() {
            motion.stale = true;
        }

        target: elastic.view.contentItem
    }

    // The view keeps its own wheel: this only listens.
    WheelHandler {
        parent: elastic.view
        enabled: elastic.scrolls
        target: null
        blocking: false
        orientation: elastic.sideways ? Qt.Horizontal : Qt.Vertical
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => elastic.wheel(event)
    }

    // Above the content, so it also sees a press that a list of rows holds; it only listens. Elastic has no size of its
    // own, so the margin covers the view.
    PointHandler {
        id: press

        margin: Math.max(elastic.view.width, elastic.view.height)
        acceptedButtons: Qt.AllButtons
    }

    FrameAnimation {
        id: frames

        running: false
        paused: motion.held
        // The first frame of a scroll has no time behind it yet.
        onTriggered: {
            motion.due = frameTime * 1000;
            elastic.Window.window?.update();
        }
    }

    // The view moves in the same round of animations, before or after this one: the shifts wait until it stands.
    Connections {
        function onAfterAnimating() {
            if (motion.due > 0 && !motion.held)
                elastic.step(motion.due);
            motion.due = 0;
        }

        target: frames.running ? elastic.Window.window : null
    }
}
