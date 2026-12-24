pragma Singleton
import QtQuick

// How a window glides to its new place and size as something re-arranges it ("Resize and re-flow", motion.md:324, and
// "A window's box while it re-flows", motion.md:506–513).
// KWin's rekta-reflow draws the windows by these rules and reads them by these names. Times are in ms since the window
// set off, `duration` the time its whole way takes.
QtObject {
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    readonly property real duration: Tokens.durationModerate
    // How long a box waits for its program to draw the new size before it glides back.
    readonly property real programWait: Geometry.aheadGlideProgramWait
    // How long a new window waits at most until the others have made room and it has drawn its size (motion.md:475).
    readonly property real newcomerWait: Geometry.aheadGlideNewWindowWait

    // How much of its way a box has behind it, exactly 1 once there.
    function progress(elapsed: real, duration: real): real {
        return FadeBack.along(0, 1, elapsed, duration, easeBase);
    }

    // How much of the new picture shows: it fades in over the end of the way, or as long from `drawnAt` on, when the
    // program had drawn it, if that is later.
    function pictureShown(elapsed: real, duration: real, drawnAt: real): real {
        const hidden = duration * Geometry.resizeContentFrom;
        return FadeBack.along(0, 1, Math.max(0, elapsed - Math.max(hidden, drawnAt)), duration - hidden, easeBase);
    }

    // Turned round, a box takes the share of the time that is left of its `whole` way (TurnRound).
    function timeBack(left: real, whole: real): real {
        return TurnRound.timeFor(duration, whole > 0 ? left / whole : 0);
    }

    // Whether the last picture stays in sight until the new one is there: only while neither side changes by more than
    // the share Geometry names.
    function keepsPicture(width: real, height: real, toWidth: real, toHeight: real): bool {
        const little = (from, to) => Math.abs(to - from) <= from * Geometry.aheadGlideKeepsPictureWithin;
        return little(width, toWidth) && little(height, toHeight);
    }

    // How much of the box and the last picture shows under a new picture fading in over them, so that both together show
    // as much of the window as `opacity` says: a see-through window gets no more opaque on its way.
    function under(opacity: real, shown: real): real {
        return opacity < 1 ? opacity * (1 - shown) / (1 - opacity * shown) : 1;
    }
}
