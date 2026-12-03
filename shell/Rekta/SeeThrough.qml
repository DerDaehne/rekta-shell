pragma Singleton
import QtQuick

// Other programs' windows seen through, as the person chose (shell.md, See-through windows): which show what lies
// behind them, how much, and how a window turns between see-through and opaque. KWin's rekta-fadeback draws them by
// these rules and keeps how much of each shows in `shown`, for the turnstile, which draws the windows itself.
QtObject {
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    // How much of each window shows now, by KWin's internal id; a window not named is opaque.
    property var shown: ({})

    // The windows seen through as chosen: none wherever glass is opaque (shell.md, See-through windows: Opaque wherever
    // glass is), and none for a choice that does not exist.
    function modeOf(chosen: string): string {
        const glassIsOpaque = Tokens.color.glass.a === 1;
        return !glassIsOpaque && (chosen === "inactive" || chosen === "all") ? chosen : "none";
    }

    // How much of a see-through window shows at a step in words, slight unless strong (shell.md, See-through windows:
    // How much).
    function stepOpacity(step: string): real {
        return step === "strong" ? Tokens.windowTranslucentStrong : Tokens.windowTranslucentSlight;
    }

    // How much of a window shows at rest (shell.md, See-through windows: Which windows, Always opaque). `inactive` sees
    // through every group but the active one, `all` every window but the active group's dialogs and popups; a window in
    // full screen or kept above all others stays opaque. `dialog` is a dialog or popup of another window, whose group it
    // belongs to.
    function opacity(mode: string, step: real, active: bool, dialog: bool, fullScreen: bool, keptAbove: bool): real {
        if (fullScreen || keptAbove || (active && dialog))
            return 1;
        return mode === "all" || (mode === "inactive" && !active) ? step : 1;
    }

    // Where a window's opacity is `elapsed` ms after it set off from `from` towards `to`: a state change
    // (motion.md:123), exactly `to` once there.
    function along(from: real, to: real, elapsed: real): real {
        return FadeBack.along(from, to, elapsed, Tokens.durationShort, easeBase);
    }

    // How much of a window of KWin's shows now.
    function shownOf(window: var): real {
        return shown[String(window.internalId)] ?? 1;
    }
}
