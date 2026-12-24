import QtQuick

// How news peeks (motion.md:421; rekta.js tileUpdate(), :5118–5165): the old one leaves over the first 0.6 of
// duration-moderate on ease-out, the new one rises over the last 0.8 on ease-in. Each travels peek-travel of its height.
QtObject {
    // 0 to 1 over duration-moderate, linear; each part eases its own share of it.
    property real phase: 1
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
    readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
    readonly property real leaving: easeOut.valueForProgress(Math.min(1, phase / Geometry.peekOutShare))
    readonly property real rising: easeIn.valueForProgress(Math.max(0, (phase - Geometry.peekInDelay) / Geometry.peekInShare))
}
