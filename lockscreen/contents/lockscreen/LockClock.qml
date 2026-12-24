import QtQuick
import Rekta

// The lock screen's clock: the time in Rekta's display step, light, with the title's line height (typography.md:208–215).
// On a monitor that is not the active one it is the inactive title (pivot-inactive, text-contrast-high), scaled down
// around its baseline, and it grows as a pivot title does when the monitor becomes the active one (motion.md, pivot strip).
// The figures of a new minute roll (Roll).
NavTitle {
    id: clock

    // How far the inactive title is scaled down from the display step, as Pivot does it.
    readonly property real ratio: Tokens.fluid(Tokens.fontSizePivotInactive, placeWidth) / Tokens.fluid(Tokens.fontSizeDisplay, placeWidth)
    property real shrink: active ? 1 : ratio
    property color ink: active ? Tokens.color.textPrimary : Tokens.color.textContrastHigh

    font.pixelSize: Tokens.fluid(Tokens.fontSizeDisplay, placeWidth)
    font.features: Typeface.tabular
    lineHeightFactor: Tokens.lineHeightTitle
    color: roll.running ? "transparent" : ink
    wrapMode: Text.NoWrap
    // A screen reader reads it once, on the monitor the user is at; a changed minute is not announced.
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.ignored: !active
    transform: Scale {
        origin.y: clock.baselineOffset
        xScale: clock.shrink
        yScale: clock.shrink
    }

    Roll {
        id: roll

        ink: clock.ink
    }

    Behavior on shrink {
        NumberAnimation {
            duration: Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }
    Behavior on ink {
        ColorAnimation {
            duration: Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }
}
