import QtQuick

// How news peeks (motion.md:421; rekta.js tileUpdate(), :5118–5165): the old one leaves over the first 0.6 of
// duration-moderate on ease-out, the new one rises over the last 0.8 on ease-in. Each travels peek-travel of its height.
QtObject {
    // 0 to 1 over duration-moderate, linear; each part eases its own share of it.
    property real phase: 1
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
    readonly property real leaving: leavingAt(phase)
    readonly property real rising: risingAt(phase)

    function leavingAt(ownPhase: real): real {
        return easeOut.valueForProgress(Math.min(1, ownPhase / Geometry.peekOutShare));
    }

    // Also for one of several that rise one after another, each in a phase of its own.
    function risingAt(ownPhase: real): real {
        return easeIn.valueForProgress(Math.min(1, Math.max(0, (ownPhase - Geometry.peekInDelay) / Geometry.peekInShare)));
    }
}
