pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// The picture the side panel shows of itself as it comes in: the panel takes its presses where it will stand
// (motion.md:51) while the picture slides in whole. Called up from away its parts rise in it (motion.md:294), in waves
// from the top, the title first, a few at most: the picture is cut into bands, each from a part's top to the next one's,
// and a band rises with what it holds. The waves keep their own clock, as Rekta's do: sent away or turned round
// meanwhile, the bands rise on while the picture moves (motion.md:81–94). Once all stands the panel draws itself.
Item {
    id: arrival

    required property Item pictured
    // The panel is on its way in.
    required property bool arriving
    // Gives the parts below the head from the top; the head ends at `headHeight` in the panel.
    required property var parts
    required property real headHeight
    readonly property bool rising: lastBand?.running ?? false
    readonly property bool shown: arriving || rising
    readonly property Band lastBand: bands.itemAt(bands.count - 1) as Band
    // Where each band begins; one that begins at the foot holds nothing.
    property list<real> tops: [0]

    function rise() {
        place();
        for (let k = 0; k < bands.count; k++)
            (bands.itemAt(k) as Band).rise();
    }

    function stand() {
        for (let k = 0; k < bands.count; k++)
            (bands.itemAt(k) as Band).stand();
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
    clip: true

    FrameAnimation {
        running: arrival.shown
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
        id: bands

        model: Geometry.greetSteps + 1

        delegate: Band {}
    }

    component Band: ShaderEffectSource {
        id: band

        required property int index
        readonly property real start: arrival.tops[index] ?? arrival.height
        readonly property real end: arrival.tops[index + 1] ?? arrival.height
        readonly property bool running: waves.running
        property real risen: 1

        function rise() {
            waves.restart();
        }

        function stand() {
            waves.complete();
        }

        objectName: "band"
        visible: height > 0
        y: start + (1 - risen) * Tokens.arriveDistance
        width: arrival.width
        height: Math.max(0, end - start)
        sourceItem: arrival.shown ? whole : null
        sourceRect: Qt.rect(0, start, width, height)
        hideSource: true

        SequentialAnimation {
            id: waves

            objectName: "waves"

            PropertyAction {
                target: band
                property: "risen"
                value: 0
            }
            PropertyAction {
                target: band
                property: "opacity"
                value: 0
            }
            PauseAnimation {
                duration: band.index * Tokens.durationGreet
            }
            ParallelAnimation {
                NumberAnimation {
                    target: band
                    property: "risen"
                    to: 1
                    duration: Tokens.durationLong
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeLanding
                }
                NumberAnimation {
                    target: band
                    property: "opacity"
                    to: 1
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeLanding
                }
            }
        }
    }
}
