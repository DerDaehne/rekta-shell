pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// The picture the side panel shows of itself as it comes in: the panel takes its presses where it will stand
// (motion.md:51) while the picture slides in whole. Called up from away its parts rise in it (motion.md, "Side panel"),
// in waves from the top, the title first, a few at most: the picture is cut into bands, each from a part's top to the
// next one's, and a band rises with what it holds. Every band reads one time, `at`, into the whole arrival: it runs on
// its own clock (sent away or turned round meanwhile, the bands rise on while the picture moves), or a finger that draws
// the panel in moves it (motion.md, "A finger on a surface"). Once all stands the panel draws itself.
Item {
    id: arrival

    required property Item pictured
    // The panel is on its way in.
    required property bool arriving
    // Gives the parts below the head from the top; the head ends at `headHeight` in the panel.
    required property var parts
    required property real headHeight
    // From the start of the first wave to the rest of the last, in ms; 0 under reduced motion, where every part stands.
    readonly property int wholeTime: Geometry.greetSteps * Tokens.durationGreet + Tokens.durationLong
    // Infinite while all stands, so that it stays so when motion is switched on.
    property real at: Infinity
    // How far a finger that caught the parts on their way may bring them, so that none jumps ahead.
    property real reach: Infinity
    readonly property bool rising: waves.running
    readonly property bool shown: arriving || at < wholeTime
    // Where each band begins; one that begins at the foot holds nothing.
    property list<real> tops: [0]

    function rise() {
        place();
        at = 0;
        runOn();
    }

    // The rest of the way, in time, for the share of it that is left.
    function runOn() {
        waves.stop();
        reach = Infinity;
        // Nothing to run stands for good, also a way of no time should motion be switched on later.
        if (at >= wholeTime) {
            stand();
            return;
        }
        waves.from = at;
        waves.duration = wholeTime - at;
        waves.start();
    }

    // A finger draws the panel in, `share` of its way: the parts have the same share of their arrival behind them.
    function lead(share: real) {
        place();
        waves.stop();
        at = share * wholeTime;
    }

    // A finger takes a panel where it will stand, `share` of its way: parts still on their way go back with it.
    function takeBack(share: real) {
        if (waves.running) {
            waves.stop();
            reach = at;
        }
        if (reach < wholeTime)
            at = Math.min(reach, share * wholeTime);
    }

    function stand() {
        waves.stop();
        at = Infinity;
        reach = Infinity;
    }

    // The bands follow their parts, as a part may come or change its height meanwhile.
    function place() {
        const next = [0, ...parts().slice(0, Geometry.greetSteps).map(part => topOf(part))];
        if (next.join() !== tops.join())
            tops = next;
    }

    // Above the part's focus ring, on a whole device pixel so that no band blurs.
    function topOf(part: Item): real {
        const ratio = Window.window?.devicePixelRatio ?? 1;
        const top = Math.max(headHeight, part.mapToItem(pictured, 0, 0).y - Geometry.focusRingReach);
        return Math.min(height, Math.round(top * ratio) / ratio);
    }

    width: pictured.width
    height: pictured.height
    visible: shown
    onHeightChanged: place()
    clip: true
    onArrivingChanged: {
        if (arriving)
            runOn();
    }

    NumberAnimation {
        id: waves

        objectName: "waves"
        target: arrival
        property: "at"
        to: arrival.wholeTime
    }

    FrameAnimation {
        // Not while a finger holds them: lead() places them as it moves, and a resting one draws no frames.
        running: arrival.arriving || waves.running
        onTriggered: arrival.place()
    }

    Rectangle {
        anchors.fill: parent
        color: Tokens.color.bg
    }

    // One picture for all bands, so the panel is drawn once a frame.
    ShaderEffectSource {
        id: whole

        objectName: "whole"
        width: parent.width
        height: parent.height
        sourceItem: arrival.shown ? arrival.pictured : null
        hideSource: true
    }

    Repeater {
        model: Geometry.greetSteps + 1

        delegate: Band {}
    }

    component Band: ShaderEffectSource {
        id: band

        required property int index
        readonly property real start: arrival.tops[index] ?? arrival.height
        readonly property real end: arrival.tops[index + 1] ?? arrival.height
        property real risen: 1

        // How much of `time`, counted from the band's own start, the arrival has behind it.
        function shareOf(time: int): real {
            const since = arrival.at - index * Tokens.durationGreet;
            return since >= time ? 1 : Math.max(0, since / time);
        }

        objectName: "band"
        visible: height > 0
        y: start + (1 - risen) * Tokens.arriveDistance
        width: arrival.width
        height: Math.max(0, end - start)
        sourceItem: arrival.shown ? whole : null
        sourceRect: Qt.rect(0, start, width, height)
        hideSource: true

        // Controllers rather than a pause before an animation: set back into a pause, a value would stay where it was.
        // None while a way takes no time: Qt's controller cannot hold an animation of 0 ms, and every part stands.
        property NumberAnimation riseWay: NumberAnimation {
            target: band
            property: "risen"
            from: 0
            to: 1
            duration: Tokens.durationLong
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeLanding
        }
        property NumberAnimation fadeWay: NumberAnimation {
            target: band
            property: "opacity"
            from: 0
            to: 1
            duration: Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeLanding
        }

        AnimationController {
            progress: band.shareOf(Tokens.durationLong)
            animation: band.riseWay.duration > 0 ? band.riseWay : null
        }

        AnimationController {
            progress: band.shareOf(Tokens.durationShort)
            animation: band.fadeWay.duration > 0 ? band.fadeWay : null
        }
    }
}
