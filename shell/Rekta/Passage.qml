import QtQuick

// The way of a surface that comes and goes (motion.md, "One curve per verb"): `entry` runs to 1 on ease-landing as it
// arrives and to 0 on ease-out as it leaves. Sent the other way midway, it turns round where it stands (TurnRound).
NumberAnimation {
    id: passage

    property real entry: 1
    required property int arriveTime
    property int leaveTime: Tokens.durationQuick
    // Held from arrive() or leave() to the end of that way, also across a turn, when `running` drops for a moment.
    property bool arriving: false
    property bool leaving: false

    signal arrived
    signal gone

    function arrive() {
        leaving = false;
        arriving = true;
        go(1, arriveTime, Tokens.easeLanding);
    }

    function leave() {
        arriving = false;
        leaving = true;
        go(0, leaveTime, Tokens.easeOut);
    }

    // Stands where it is, for a finger to move it by `entry`.
    function halt() {
        stop();
        arriving = false;
        leaving = false;
    }

    function go(end: real, wholeTime: int, curve: var) {
        stop();
        to = end;
        duration = TurnRound.timeFor(wholeTime, Math.abs(end - entry));
        easing.bezierCurve = curve;
        start();
    }

    target: passage
    property: "entry"
    easing.type: Easing.Bezier

    onFinished: {
        const left = leaving;
        arriving = false;
        leaving = false;
        if (left)
            gone();
        else
            arrived();
    }
}
