pragma Singleton
import QtQuick

// Other programs' windows seen through, as the person chose (shell.md:206–242): which show what lies
// behind them, how much, and how a window turns between see-through and opaque. KWin's rekta-fadeback draws them by
// these rules and keeps how much of each shows in `shown`, for the turnstile, which draws the windows itself.
QtObject {
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    // How much of each window shows now, by KWin's internal id; a window not named is opaque.
    property var shown: ({})
    // What lies behind a see-through window blurs as it does behind glass (shell.md:232–234, Blurred behind, as glass
    // is); rekta-fadeback reads both by these names.
    readonly property int blurPasses: Geometry.glassBlurPasses
    readonly property real blurOffset: Geometry.glassBlurOffset

    // The windows seen through as chosen: none wherever glass is opaque (shell.md:235–238, Opaque wherever
    // glass is), and none for a choice that does not exist.
    function modeOf(chosen: string): string {
        const glassIsOpaque = Tokens.color.glass.a === 1;
        return !glassIsOpaque && (chosen === "inactive" || chosen === "all") ? chosen : "none";
    }

    // How much of a see-through window shows at a step in words, slight unless strong (shell.md:225–228, with
    // "slight (the default …)" at :226).
    function stepOpacity(step: string): real {
        return step === "strong" ? Tokens.windowTranslucentStrong : Tokens.windowTranslucentSlight;
    }

    // How much of a window shows at rest (shell.md:217–224 Which windows, :229–231 Always opaque). `inactive` sees
    // through every group but the active one, `all` every window but the active group's dialogs and popups; a window in
    // full screen or kept above all others stays opaque. `dialog` is a dialog or popup of another window, whose group it
    // belongs to.
    function opacity(mode: string, step: real, active: bool, dialog: bool, fullScreen: bool, keptAbove: bool): real {
        if (fullScreen || keptAbove || (active && dialog))
            return 1;
        return mode === "all" || (mode === "inactive" && !active) ? step : 1;
    }

    // Where a window's opacity is `elapsed` ms after it set off from `from` towards `to`: a state change
    // (motion.md:370), exactly `to` once there. Turned round on the way it has the share of the time that is left of the
    // `whole` change, how much a window's opacity differs between its ends (TurnRound).
    function along(from: real, to: real, elapsed: real, whole: real): real {
        return FadeBack.along(from, to, elapsed, TurnRound.timeFor(Tokens.durationShort, Math.abs(to - from) / whole), easeBase);
    }

    // How much of a window of KWin's shows now.
    function shownOf(window: var): real {
        return shown[String(window.internalId)] ?? 1;
    }
}
