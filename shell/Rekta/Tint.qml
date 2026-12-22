import QtQuick

// The tint `hover` laid over a part under the pointer or a press: it fades both ways over duration-short on ease-base
// whatever it lies on, and turns round from where it stands (motion.md, "State", "Turning round"; rekta.css:129–131).
Rectangle {
    id: tint

    property bool lit

    anchors.fill: parent
    color: Tokens.color.hover
    opacity: lit ? 1 : 0

    Behavior on opacity {
        id: fading

        onTargetValueChanged: run.duration = TurnRound.timeFor(Tokens.durationShort, Math.abs(targetValue - tint.opacity))

        NumberAnimation {
            id: run

            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }
}
