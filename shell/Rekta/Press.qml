import QtQuick

// The one answer to a press (motion.md, "Press"; rekta.css:234–238, :372–377; rekta.js press()): what is pressed sinks
// over duration-press and comes back over duration-short, both on ease-base and each from where it stands ("Turning
// round"). The part that is pressed says when it is held and draws the sink: a tile tilts as well, the others scale by
// `rowScale`. What answers by changing (a toggle button, segments, a toggle, a slider) has none.
QtObject {
    id: press

    property bool held: false
    // Stays down although let go, until this ends: a tile that opened a place, while the place turns.
    property bool kept: false
    // Where it was pressed, -1 to 1 from the centre; 0 0 for the keyboard.
    property real x: 0
    property real y: 0
    property double since: 0
    // How far it has sunk, 0 to 1.
    property real sink: held || kept ? 1 : 0
    readonly property real rowScale: 1 - sink * (1 - Tokens.rowPressScale)

    function start(px: real, py: real) {
        letGo.stop();
        x = px;
        y = py;
        since = Date.now();
        held = true;
    }

    // Lets go now, or no sooner than duration-press after the press began, so a quick press shows the whole sink.
    function release(now: bool) {
        const wait = now ? 0 : Math.max(0, Tokens.durationPress - (Date.now() - since));
        if (wait === 0) {
            letGo.stop();
            held = false;
            return;
        }
        letGo.interval = wait;
        letGo.restart();
    }

    // A key acts as it goes down; the part shows the whole sink once.
    function tap() {
        start(0, 0);
        release(false);
    }

    // Follows a control's TapHandler while the control `acts`. A finger's tap shows the whole sink however short it is;
    // a mouse's comes back from where it stands, as `:active` does. Given up for a scroll, either comes back at once.
    function follow(handler: TapHandler, acts: bool) {
        if (handler.pressed && acts)
            start(0, 0);
        else if (held)
            release(handler.point.device?.type !== PointerDevice.TouchScreen);
    }

    property Timer letGo: Timer {
        onTriggered: press.held = false
    }

    Behavior on sink {
        id: sinking

        onTargetValueChanged: run.duration = targetValue > 0 ? Tokens.durationPress : TurnRound.timeFor(Tokens.durationShort, press.sink)

        NumberAnimation {
            id: run

            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }
}
