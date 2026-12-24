import QtQuick
import Rekta

// The same thing, moved (motion.md, "Glide"): across a surface, on ease-base.
NumberAnimation {
    duration: Tokens.durationModerate
    easing.type: Easing.Bezier
    easing.bezierCurve: Tokens.easeBase
}
