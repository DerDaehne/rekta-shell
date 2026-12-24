import QtQuick
import Rekta

// Something that comes onto the stage's screen and leaves it (motion.md, "Arrive and leave" and "From the edge"): it
// arrives from `arriveBy` away over duration-long, whole after duration-short, and leaves by `leaveBy`. Sent away or
// called back on its way it goes on from where it stands, without waves (Passage; motion.md, "Turning round").
Item {
    id: part

    required property bool here
    // Its wave in the arrival of its place, a duration-greet after the one before.
    property int wave: 0
    // From the trailing edge, whole all the way; else from below, with a fade.
    property bool fromEdge: false
    property real arriveBy: Tokens.arriveDistance
    property real leaveBy: Tokens.nudgeDistance
    property int leaveTime: Tokens.durationQuick
    readonly property alias way: wayOn
    // How far the way it is on leads; it changes only at the ends of the way, never midway.
    property real reach: arriveBy
    readonly property real shift: (1 - way.entry) * reach

    signal gone

    function come() {
        if (way.entry === 0 && turn.interval > 0)
            turn.restart();
        else
            arrive();
    }

    function arrive() {
        if (way.entry === 0)
            reach = arriveBy;
        way.arrive();
        fade.arrive();
    }

    function leave() {
        turn.stop();
        if (way.entry === 1)
            reach = leaveBy;
        way.leave();
        fade.leave();
    }

    visible: way.entry > 0
    opacity: fromEdge ? 1 : fade.entry
    transform: Translate {
        x: part.fromEdge ? part.shift : 0
        y: part.fromEdge ? 0 : part.shift
    }
    onHereChanged: here ? come() : leave()
    Component.onCompleted: if (here)
        come()

    Timer {
        id: turn

        interval: part.wave * Tokens.durationGreet
        onTriggered: part.arrive()
    }

    Passage {
        id: wayOn

        entry: 0
        arriveTime: Tokens.durationLong
        leaveTime: part.leaveTime
        onGone: part.gone()
    }

    Passage {
        id: fade

        entry: 0
        arriveTime: Tokens.durationShort
        leaveTime: part.leaveTime
    }
}
