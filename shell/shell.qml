// Qt since 6.8 collects garbage in steps and can forget live objects created during one, whose declared properties then read
// undefined (QTBUG-152364): collect in one go. Remove this once every Qt the shell runs on has the fix, which 6.12.1 and 6.11 lack.
//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 0
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Rekta
import RektaShell.Pace
import Settings
import Start
import "services"

ShellRoot {
    id: shell

    // Set by the starter; a checkout run through qs alone has none.
    readonly property string version: Quickshell.env("REKTA_VERSION") || "unknown"

    Component.onCompleted: console.info(`rekta-shell ${version}`)

    SystemMotion {}

    PaceByFrames {}

    // The splash fades onto the ground, the Start's surface ready over it; then the bar and the Start come in.
    SplashEnd {
        id: splash

        ready: Array.from(grounds.instances).every(ground => (ground as Ground).drawn) && (start.drawn || !start.visible)
    }

    // The side panel writes the sizes of its tiles and the shortcut for tiling the arrangement; every other setting is
    // the app's alone, which the shell only follows.
    SettingsFiles {
        id: settingsFiles

        writableKeys: ["panelWide", "tilingWide", "tilingTall"]
    }

    Binding {
        target: Prefs
        property: "contrast"
        value: settingsFiles.value("contrast")
    }

    Binding {
        target: Prefs
        property: "transparency"
        value: settingsFiles.value("transparency")
    }

    Binding {
        target: Prefs
        property: "density"
        value: settingsFiles.value("density")
    }

    Binding {
        target: Prefs
        property: "ground"
        value: settingsFiles.value("ground")
    }

    Binding {
        target: Prefs
        property: "accent"
        value: settingsFiles.accent
    }

    Binding {
        target: Prefs
        property: "theme"
        value: settingsFiles.theme
    }

    Windows {
        id: running
    }

    Clipboard {
        id: clipboard

        settings: settingsFiles
        activeApplication: running.active?.appId ?? ""
    }

    Media {
        id: music
    }

    Tray {
        id: backgroundApps
    }

    Launcher {
        id: appLauncher
    }

    ReadoutSources {
        id: keys

        media: music
    }

    SystemState {
        id: systemState

        sink: keys.sink
        doNotDisturb: sidePanel.doNotDisturb
        previewNodes: start.previewNodes
        storageFull: notifications.board.storageFull
        storageText: notifications.board.storageText
        storageRemedy: notifications.board.storageNotice !== null
    }

    PrimaryScreen {
        id: primary
    }

    FadeBackEffect {
        id: fadeBackEffect

        buildVersion: Quickshell.env("REKTA_BUILD_VERSION") ?? ""
    }

    SeeThroughWindows {
        effect: fadeBackEffect
        chosen: settingsFiles.value("seeThrough")
        step: settingsFiles.value("seeThroughStep")
    }

    // libexec/rekta-kwin puts this directory on KWin's XDG_CONFIG_DIRS.
    FileView {
        id: tilingFile

        property bool writeFailed: false

        path: `${Rules.stateDir(Quickshell.env("XDG_STATE_HOME"), Quickshell.env("HOME"))}/kwin/kwinrc`
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        // Its text is by now the one that was not written.
        onSaveFailed: error => {
            console.warn(`rekta-shell: cannot write ${path}: ${FileViewError.toString(error)}; windows keep tiling as before`);
            writeFailed = true;
            reload();
            waitForJob();
        }
    }

    Tiling {
        id: tiling

        settings: settingsFiles
        screens: primary.screens
        windows: running
        primaryScreen: primary.screen
        file: tilingFile
        sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""

        onTold: (icon, text, screen) => keys.readout.arrangementTold(icon, text, screen)
        onRefused: file => {
            sounds.board.refused();
            toasts.toaster.show(`nicht gewechselt: ${file} ließ sich nicht schreiben.`, { status: "error" });
        }
    }

    GlobalShortcut {
        name: "tiling"
        text: "Switch the tiling arrangement"
        keys: [Qt.MetaModifier | Qt.Key_U]
        onPressed: tiling.switchArrangement()
    }

    Commands {
        id: shellCommands

        launcher: appLauncher
        panel: sidePanel
        session: sessionBanner
        keyMap: shortcutList
        clipboard: clipboardList
        sink: keys.sink
        banner: systemBanner

        onTold: (what, value) => what === "quiet" ? keys.readout.quietSet(value) : keys.readout.soundSet(value)
    }

    Notifications {
        id: notifications

        toaster: toasts.toaster
        windows: running
        launcher: appLauncher
        // A full-screen window on the primary screen, or "nicht stören": only critical ones toast.
        quiet: running.fullScreenOn(primary.screen) || sidePanel.doNotDisturb
        onSounding: notification => sounds.board.arrived(notification)
        onWorkFailed: sounds.board.refused()
    }

    Sounds {
        id: sounds

        on: settingsFiles.value("sounds")
        musicPlays: music.player !== null
        inCall: systemState.words.microphoneInUse
        doNotDisturb: sidePanel.doNotDisturb
        fullScreen: running.fullScreenOn(primary.screen)
    }

    Sky {
        id: skyPicture

        chosen: settingsFiles.value("background") === "sky"
    }

    OwnPicture {
        id: ownPicture

        chosen: settingsFiles.value("background") === "picture"
        path: settingsFiles.value("backgroundPicture")
    }

    Variants {
        id: grounds

        model: primary.screens

        Ground {
            settings: settingsFiles
            sky: skyPicture
            own: ownPicture
        }
    }

    Variants {
        id: bars

        model: primary.screens

        Bar {
            windows: running
            media: music
            notices: notifications.board
            tray: backgroundApps
            readout: keys.readout
            status: systemState.words
            primaryScreen: primary.screen
            controlPanel: sidePanel
            arrived: splash.arrived
            toastHost: toasts
            startOpen: start.opened
            startLeavesWithKeyboard: start.leavesWithKeyboard

            onCleanUp: notifications.board.cleanUp()
        }
    }

    Variants {
        model: primary.screens

        ReadoutSurface {
            readout: keys.readout
            windows: running
            primaryScreen: primary.screen
        }
    }

    StartSurface {
        id: start

        searchEscape: settingsFiles.value("searchEscape")
        showRecent: settingsFiles.value("showRecent")
        commands: shellCommands.list
        metaHold: shortcutList.hold
        windows: running
        launcher: appLauncher
        notices: notifications.board
        media: music
        primaryScreen: primary.screen
        topInset: systemBanner.zone
        arrived: splash.arrived
        toaster: toasts.toaster
        fadeBack: fadeBackEffect
        panelHasKeyboard: sidePanel.hasKeyboard
        panelOpen: sidePanel.shownFacet >= 0
        panelScreen: sidePanel.shownOn
    }

    ControlPanel {
        id: sidePanel

        settings: settingsFiles
        toaster: toasts.toaster
        windows: running
        launcher: appLauncher
        primaryScreen: primary.screen
        sink: keys.sink
        source: keys.source
        brightness: keys.brightness
        notices: notifications.board
        media: music
        networkManagerRunning: systemState.networkManagerRunning
        fadeBack: fadeBackEffect
        battery: systemState.battery

        // Under the session banner the Start waits: asked now, KWin would hand it the banner's keyboard.
        onPanelClosed: {
            if (!sessionBanner.visible)
                start.takeKeyboardBack();
        }
        onSessionAsked: sessionBanner.show("")
        onRefused: sounds.board.refused()
        onVolumeSet: sounds.board.volumeSet()
    }

    SessionSurface {
        id: sessionBanner

        launcher: appLauncher
        primaryScreen: primary.screen
        fadeBack: fadeBackEffect
        toaster: toasts.toaster

        onVisibleChanged: {
            if (visible)
                clipboardList.hide();
        }
        // While the session is left, the surface leaving holds the keyboard; the Start asks again once that one goes.
        onGone: {
            if (!sessionBanner.leaving)
                start.takeKeyboardBack();
        }
        onLaunched: start.stepAside()
    }

    LeaveSurface {
        primaryScreen: primary.screen
        leaving: sessionBanner.leaving
        holdsKeyboard: sessionBanner.windowsBack

        onVisibleChanged: {
            if (!visible)
                start.takeKeyboardBack();
        }
    }

    // KWin closes every grabbing popup when another program takes the keyboard; the bars' floating surfaces that waited
    // unseen for the leaving Start go the same way.
    Connections {
        target: start

        function onKeyboardTaken() {
            for (const bar of bars.instances)
                (bar as Bar).closeFloats("popup-done");
        }
    }

    // The Start is a whole place: a panel open as it opens slides out instead of lying blurred under its glass.
    Connections {
        target: start

        function onOpenedChanged() {
            if (!start.opened)
                return;
            shellCommands.readKeys();
            sidePanel.close();
            clipboardList.hide();
        }
    }

    // Ctrl+Alt+Del, and KDE's own prompts to log out, restart or shut down. The banner takes the side panel's place, as
    // from "sitzung …": KWin hands the keyboard on to a window or the Start once the banner goes, never to the panel.
    LogoutPrompt {
        sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""

        onRequested: kind => {
            KeyboardHand.led();
            sidePanel.close();
            sessionBanner.show(kind);
        }
    }

    // KWin still runs another fade-back after an update: "abmelden" opens the banner as KDE's prompt to log out does.
    StaleEffectHint {
        toaster: toasts.toaster
        stale: fadeBackEffect.stale
        quiet: notifications.quiet
        arrived: splash.arrived

        onSessionAsked: focusOn => {
            sidePanel.close();
            sessionBanner.show(focusOn);
        }
    }

    NoticeCount {
        sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""
        count: notifications.board.unseen
    }

    ActionProviders {
        id: actionProviders

        sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""
        apps: start.apps
    }

    // Only the bus offers the apps' desktop actions; the Start's search keeps to the shell's own commands.
    Actions {
        id: actionRegistry

        commands: shellCommands.list
        apps: start.apps
        provided: actionProviders.list
    }

    // What other programs may read of the shell, beside its actions.
    ShellState {
        id: readableState

        dark: sidePanel.dark
        dusk: Prefs.dusk
        black: Prefs.black
        moreContrast: Prefs.moreContrast
        reducedTransparency: Prefs.reducedTransparency
        doNotDisturb: sidePanel.doNotDisturb
        doNotDisturbEnds: sidePanel.quiet.endsAt
        unseen: notifications.board.unseen
        toast: toasts.toaster.open
        toastHasKeyboard: toasts.hasKeyboard
        surfaces: [
            { name: "start", open: start.shown, keyboard: start.hasKeyboard },
            { name: "controls", open: sidePanel.shownFacet === 0, keyboard: sidePanel.shownFacet === 0 && sidePanel.hasKeyboard },
            { name: "notifications", open: sidePanel.shownFacet === 1, keyboard: sidePanel.shownFacet === 1 && sidePanel.hasKeyboard },
            { name: "session", open: sessionBanner.visible, keyboard: sessionBanner.hasKeyboard },
            { name: "key-map", open: shortcutList.visible, keyboard: shortcutList.hasKeyboard },
            { name: "clipboard", open: clipboardList.open, keyboard: clipboardList.hasKeyboard },
            ...[].concat(...bars.instances.map(bar => (bar as Bar).floats))
        ]
    }

    ActionsInterface {
        shellVersion: shell.version
        sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""
        entries: actionRegistry.list
        shellState: readableState
    }

    FreeSpace {
        watching: notifications.board.storageFull

        onChecked: enough => notifications.board.storageChecked(enough)
    }

    SystemBanner {
        id: systemBanner

        states: systemState.banners
        primaryScreen: primary.screen
        fullScreen: running.fullScreenOn(primary.screen)
        controlPanel: sidePanel
        toaster: toasts.toaster
        barWords: bars.instances.find(bar => bar.modelData === primary.screen)?.saidWords ?? []

        onCleanUp: notifications.board.cleanUp()
    }

    // `?` in the side panel: the panel goes, as for the session banner, and the key map takes the keyboard.
    KeyMapSurface {
        id: shortcutList

        launcher: appLauncher
        primaryScreen: primary.screen
        fadeBack: fadeBackEffect
        keepsClipboard: clipboard.enabled

        onAsked: {
            sidePanel.close();
            shortcutList.show();
        }
    }

    ClipboardSurface {
        id: clipboardList

        history: clipboard
        toaster: toasts.toaster
        launcher: appLauncher
        primaryScreen: primary.screen
        locked: sounds.board.locked
        sheetOpen: sessionBanner.visible || shortcutList.hasKeyboard

        onOpening: sidePanel.close()
        onCopied: keys.readout.copied()
        // Not from a surface that took the palette's place.
        onClosed: {
            if (!clipboardList.open && !sessionBanner.visible && !shortcutList.visible && sidePanel.shownFacet < 0)
                start.takeKeyboardBack();
        }
    }

    Toasts {
        id: toasts

        primaryScreen: primary.screen

        onNothingUrgent: keys.readout.nothingUrgent()
    }
}
