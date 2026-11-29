pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Rekta
import Session
import Settings
import "services"

// The session banner's surface: the whole primary screen, above every window, the app bar and the Start, the screen
// behind shaded and blurred until an action clears both. It is mapped only while the banner shows and holds the
// keyboard meanwhile; once it has gone, KWin gives the keyboard back to the window that had it. Namespace "dock": KWin
// types a layer surface by its namespace only and takes any other for a normal window, which window-managing scripts
// move (a tiling script pushes it into the area beside the app bar); of the special types, dock is the one KWin's own
// effects leave alone (fading popups fade splash and on-screen-display surfaces, sliding notifications slide
// notification ones). Written "DOCK": KWin ignores the case as it types a surface, and its fade-back knows this one, apart
// from the app bar's "docK" and the key map's "Dock", by the case alone. That effect fades the surface as the banner
// tells it, and KWin's blur with it; outside the rekta session nothing answers.
// ponytail: a new layer surface takes some 60ms to its first frame, so the first frames of the way in may not show;
// keep the surface mapped, as the Start does, should that show.
PanelWindow {
    id: surface

    required property Launcher launcher
    required property ShellScreen primaryScreen
    // KWin's fade-back, which fades the surface and its blur as the sheet tells it.
    required property FadeBackEffect fadeBack
    // Says why the user was not switched.
    required property Toaster toaster
    // As the session is left for another user, see SessionActions.
    readonly property alias leaving: session.leaving
    readonly property alias windowsBack: session.windowsBack
    readonly property bool hasKeyboard: banner.Window.active

    // The banner has gone, and with it the surface.
    signal gone
    // An action started an app.
    signal launched

    // Opens with the focus on the named action ("lock", "switchUser", "logout", "reboot", "shutdown", "systemMonitor"),
    // or on "sperren" for any other name.
    function show(focusOn: string) {
        banner.show(focusOn);
    }

    screen: primaryScreen
    anchors.left: true
    anchors.right: true
    anchors.top: true
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: primaryScreen !== null && banner.open
    WlrLayershell.namespace: "DOCK"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    // A deliberate deviation, as for the app bar: KWin blurs at the strength of its blur effect, not the shading's
    // blur(4px) (rekta.css:1107).
    BackgroundEffect.blurRegion: BlurRegion {
        shading: true
        behind: banner.shaded ? banner : null
    }

    SessionBanner {
        id: banner

        anchors.fill: parent
        focus: true
        actions: session.actions
        onClosed: surface.gone()
        onSurfaceOpacityChanged: surface.fadeBack.tell("setSheetOpacity", [surface.WlrLayershell.namespace, banner.surfaceOpacity], "sd")
    }

    SessionActions {
        id: session

        launcher: surface.launcher
        toaster: surface.toaster
        seatPath: Quickshell.env("XDG_SEAT_PATH") ?? ""
        // From the list rather than byId(), so it follows the entries as they are read and change.
        systemMonitor: Array.from(DesktopEntries.applications.values).find(entry => entry.id === "org.kde.plasma-systemmonitor") ?? null
        reportFile: report.text()

        onLaunched: surface.launched()
    }

    UserFile {
        id: report

        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/rekta-shell/report.json`
    }

    IpcHandler {
        target: "session"

        // Not "show": `qs ipc call session show` describes the target instead of calling it.
        function open(): void {
            surface.show("");
        }
    }
}
