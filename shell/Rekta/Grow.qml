pragma ComponentBehavior: Bound

import QtQuick

// Growing into a level (motion.md, "Growing into a level", as resize and re-flow; rekta.js grow(), :2157–2170): an item
// starts on a box that showed and scales to its own from its top left corner over duration-moderate on ease-base, so
// each of its edges glides from that box's to its own. Its fill turns from the one it starts with to its own on the same
// curve, and its content stays hidden until resize-content-from of the time, then fades in evenly. It lies above its
// siblings meanwhile, and its own transforms (a tile's press) give way to the growing, as a web animation replaces an
// element's transform. A level grows out of its opener tile so, and the tile out of the level's box on the way back.
// Turned round midway it takes the share of the time that is left of its way (motion.md, "Turning round"). Without
// motion, or without a box to start on, it stands at once.
QtObject {
    id: grow

    // What grows, from start() until it rests: an item with `fillFrom`, a colour laid over its own fill, and
    // `contentOpacity`.
    property Item item: null
    readonly property bool running: run.running
    // The share of the way, eased, and of the time.
    property real progress: 1
    // How much of the whole way the running growth had before it, and how much is behind it, also after several turns.
    property real wayLeft: 1
    readonly property real covered: 1 - wayLeft * (1 - progress)
    property real elapsed: 1
    // The box it starts on and the one it rests on, in its parent.
    property rect from
    property rect to
    property color fill
    property real duration: Tokens.durationModerate
    // Its own transforms, kept aside while it grows.
    property var kept: []

    readonly property Scale size: Scale {
        xScale: grow.scaleFrom(grow.from.width, grow.to.width)
        yScale: grow.scaleFrom(grow.from.height, grow.to.height)
    }
    readonly property Translate shift: Translate {
        x: (1 - grow.progress) * (grow.from.x - grow.to.x)
        y: (1 - grow.progress) * (grow.from.y - grow.to.y)
    }
    readonly property Binding fillHeld: Binding {
        target: grow.item
        property: "fillFrom"
        value: Qt.alpha(grow.fill, 1 - grow.progress)
        when: grow.running
    }
    readonly property Binding contentHeld: Binding {
        target: grow.item
        property: "contentOpacity"
        value: Math.max(0, grow.elapsed - Geometry.resizeContentFrom) / (1 - Geometry.resizeContentFrom)
        when: grow.running
    }
    readonly property Binding lifted: Binding {
        target: grow.item
        property: "z"
        value: 1
        when: grow.running
    }
    readonly property ParallelAnimation run: ParallelAnimation {
        objectName: "growRun"
        onFinished: grow.letGo()

        NumberAnimation {
            target: grow
            property: "progress"
            from: 0
            to: 1
            duration: grow.duration
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
        NumberAnimation {
            target: grow
            property: "elapsed"
            from: 0
            to: 1
            duration: grow.duration
        }
    }

    // Exact at both ends, as the share runs from 0 to 1.
    function scaleFrom(start: real, own: real): real {
        return (1 - progress) * (own > 0 ? start / own : 1) + progress;
    }

    // Starts `target` on `box`, in its parent, with `startFill`, after what grew before has come to rest; one that does
    // not show stands at once. `share` is how much of the way lies before it.
    function start(target: Item, box: rect, startFill: color, share: real) {
        complete();
        if (Tokens.durationModerate === 0 || !target?.visible || target.width <= 0 || target.height <= 0 || box.width <= 0 || box.height <= 0)
            return;
        progress = 0;
        elapsed = 0;
        from = box;
        to = Qt.rect(target.x, target.y, target.width, target.height);
        fill = startFill;
        wayLeft = share;
        duration = TurnRound.timeFor(Tokens.durationModerate, share);
        kept = Array.from(target.transform);
        item = target;
        target.transform = [size, shift];
        run.start();
    }

    // At rest at once: on its own box, in its own fill, its content whole.
    function complete() {
        run.stop();
        progress = 1;
        elapsed = 1;
        letGo();
    }

    function letGo() {
        if (!item)
            return;
        item.transform = kept;
        kept = [];
        item = null;
    }
}
