pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import Rekta
import RektaShell.Apps
import org.kde.plasma.workspace.dbus as DBus
import Notices
import State
import Settings
import Panel
import Start
import "services"

// The side panel's surface at the trailing edge of the screen it opens on: as wide as the panel, from the top down to
// the app bar, over the windows, which keep their size; on the app bar's layer, so a full-screen window lies above it and
// a toast covers its foot. It is mapped from the start, as the Start is: a new surface builds its renderer in its first
// frame, which holds up every window of the shell for some 30ms. Away it takes no input and no keys, and under a
// full-screen window it is not mapped, which leaves that window the screen. It takes the keyboard as the panel opens,
// which raises it above the open Start on that layer; a click into a window takes the keyboard without closing the panel.
PanelWindow {
    id: surface

    required property Launcher launcher
    // The running windows: a full-screen one has the screen to itself while the panel is away.
    required property Windows windows
    // Writes the density and the sizes of the tiles; every other setting is the app's alone.
    required property Layers settings
    // Shows the toast that offers undo after a change of a tile's size.
    required property Toaster toaster
    required property ShellScreen primaryScreen
    // The default audio devices, bound by their tracker so their volume and muted are valid.
    required property PwNode sink
    required property PwNode source
    // The displays powerdevil can dim, shared with the key readout.
    required property ScreenBrightness brightness
    required property NoticeBoard notices
    // The media players, for "läuft gerade".
    required property Media media
    // NetworkManager runs; Networking is read only then (SystemState has the one watcher).
    required property bool networkManagerRunning
    // KWin's fade-back, which holds the right edge for a finger only while the panel is away.
    required property FadeBackEffect fadeBack
    // The display battery, for the tile "akku".
    required property Battery battery
    // The screen it opens on, null once that one has gone; the panel hides meanwhile.
    property ShellScreen shownOn: primaryScreen
    readonly property alias doNotDisturb: controls.doNotDisturb
    // "nicht stören" and how long it lasts.
    readonly property alias quiet: controls.quiet
    readonly property alias dark: controls.dark
    // The facet it shows until it has gone (0 "steuerung", 1 "meldungen"), -1 while it is away.
    readonly property int shownFacet: shownOn !== null && panel.open ? panel.currentIndex : -1
    readonly property bool hasKeyboard: panel.Window.active
    // Untyped, as qmllint sees Pipewire's own opaque copy of the model type, which lacks `values`.
    readonly property var nodes: Pipewire.nodes
    // The sound cards and other audio devices, not the programs playing or recording.
    readonly property list<PwNode> audioDevices: nodes.values.filter(node => node.audio && !node.isStream)
    // The programs playing and recording, tracked so their properties and audio are valid.
    readonly property list<PwNode> streams: nodes.values.filter(node => node.isStream)
    // The network cards, only once NetworkManager runs; untyped for the same reason.
    readonly property var networkModel: networkManagerRunning ? Networking.devices : null
    readonly property var networkDevices: networkModel?.values ?? []

    // The panel has gone, and with it the surface.
    signal panelClosed
    // "sitzung …": the panel goes, and the session banner is to come.
    signal sessionAsked

    // Opens the panel on a screen with a facet, or closes it when that facet shows there already.
    function toggle(onScreen: ShellScreen, index: int, byPointer: bool) {
        if (shownOn !== onScreen) {
            shownOn = onScreen;
            panel.show(index, byPointer);
            return;
        }
        panel.toggle(index, byPointer);
    }

    // Opens "steuerung" on a screen, at a place of it (a name from Controls.places) or at the top.
    function openAt(onScreen: ShellScreen, place: string, byPointer: bool) {
        shownOn = onScreen;
        panel.show(0, byPointer);
        panel.reveal(controls.places[place] ?? null);
    }

    function close() {
        panel.close();
    }

    // Whether it shows a facet on a screen, until it has gone.
    function shows(onScreen: ShellScreen, index: int): bool {
        return visible && shownOn === onScreen && panel.shows(index);
    }

    // A swipe draws the panel in on the primary screen.
    function drawIn(share: real) {
        if (!panel.open)
            shownOn = primaryScreen;
        panel.drawIn(share);
    }

    // KWin holds the right edge for a finger that draws the panel in only while the panel is away.
    function tellKWin() {
        fadeBack.tell("setPanelShown", [panel.open], "b");
    }

    function setDark(on: bool) {
        controls.setDark(on);
    }

    function setDoNotDisturb(on: bool) {
        controls.setDoNotDisturb(on);
    }

    // Run by hand on the desktop (`qs --path`), the shell shares the host's system bus: only the session's own shell
    // acts on it, elsewhere it logs.
    function actOnSystemBus(what: string, act: var) {
        if (launcher.starts)
            act();
        else
            console.info(`ControlPanel: would ${what}`);
    }

    screen: shownOn
    anchors.right: true
    anchors.top: true
    anchors.bottom: true
    implicitWidth: panel.panelWidth
    // No zone of its own (Quickshell's Auto would keep its width clear), yet clear of the app bar's.
    exclusionMode: ExclusionMode.Normal
    color: "transparent"
    visible: shownOn !== null && (panel.open || !windows.fullScreenOn(shownOn))
    mask: Region {
        item: panel.open ? panel : null
    }
    // A dock to KWin: a namespace it does not know makes a normal window, which tiling scripts move like an app's.
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: panel.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    SidePanel {
        id: panel

        anchors.fill: parent
        focus: true
        titles: ["steuerung", "meldungen"]
        onClosed: surface.panelClosed()
        onOpenChanged: surface.tellKWin()
        Component.onCompleted: surface.tellKWin()

        Controls {
            id: controls

            // PowerProfiles is asked only once the daemon runs: asked before, it would have the system bus start it.
            battery: surface.battery
            userName: Quickshell.env("USER") ?? ""
            hasPowerProfiles: powerProfiles.registered
            powerProfile: hasPowerProfiles ? PowerProfiles.profile : PowerProfile.Balanced
            hasPerformanceProfile: hasPowerProfiles && PowerProfiles.hasPerformanceProfile
            choice: surface.media.choice
            density: surface.settings.value("density")
            onDensityChosen: density => surface.settings.set("density", density)
            output: surface.sink
            input: surface.source
            displays: surface.brightness.displays
            onBrightnessChosen: (name, value) => surface.brightness.setBrightness(name, value)
            outputs: surface.audioDevices.filter(node => node.isSink)
            inputs: surface.audioDevices.filter(node => !node.isSink)
            streams: surface.streams
            ownProcessId: Quickshell.processId
            iconFor: name => Quickshell.iconPath(name, true)
            onRun: command => surface.launcher.run(command)
            onLockAsked: surface.launcher.lock()
            // Run by hand on the desktop, the shell shares the host's system bus: only the session's own shell sets
            // the profile.
            onPowerProfileChosen: profile => {
                if (surface.launcher.starts)
                    PowerProfiles.profile = profile;
                else
                    console.info(`ControlPanel: would set the power profile ${PowerProfile.toString(profile)}`);
            }
            onSessionAsked: {
                panel.close();
                surface.sessionAsked();
            }
            onDeviceChosen: node => {
                if (node.isSink)
                    Pipewire.preferredDefaultAudioSink = node;
                else
                    Pipewire.preferredDefaultAudioSource = node;
            }
            // Bluetooth is asked only once BlueZ runs, for the same reason as PowerProfiles. Quickshell's type info names the
            // adapter's type without its C++ namespace, so qmllint cannot resolve it.
            bluetooth: bluez.registered ? Bluetooth.defaultAdapter : null // qmllint disable unresolved-type
            // Untyped, as with Pipewire's model above.
            bluetoothDevices: (controls.bluetooth?.devices.values ?? []).filter(device => device.paired || device.bonded)
            onBluetoothChosen: on => surface.actOnSystemBus(`switch bluetooth ${on ? "on" : "off"}`, () => controls.bluetooth.enabled = on)
            onConnectionChosen: (device, connect) => surface.actOnSystemBus(`${connect ? "connect" : "disconnect"} ${device.name}`, () => connect ? device.connect() : device.disconnect())
            sheets: panel.sheets
            levels: panel.levels
            floats: panel.floatLayer
            toaster: surface.toaster
            wide: surface.settings.value("panelWide")
            wideReason: surface.settings.faultWord
            onSizeChosen: (area, columns) => PanelTiles.write(surface.settings, area, columns)
            // NetworkManager is asked only once it runs, for the same reason as BlueZ. Quickshell's models are untyped.
            networking: surface.networkManagerRunning ? Networking : null
            wifiDevice: surface.networkDevices.find(device => device.type === DeviceType.Wifi) ?? null
            wiredDevice: surface.networkDevices.find(device => device.type === DeviceType.Wired) ?? null
            onWifiChosen: on => surface.actOnSystemBus(`switch wifi ${on ? "on" : "off"}`, () => Networking.wifiEnabled = on)
            onScanWanted: on => surface.actOnSystemBus(`${on ? "start" : "stop"} scanning for networks`, () => {
                if (controls.wifiDevice)
                    controls.wifiDevice.scannerEnabled = on;
            })
            onNetworkChosen: network => surface.actOnSystemBus(`join ${network.name}`, () => network.connect())
            onPasswordChosen: (network, password) => surface.actOnSystemBus(`join ${network.name} with a password`, () => network.connectWithPsk(password))
            onDisconnectAsked: network => surface.actOnSystemBus(`leave ${network.name}`, () => network.disconnect())
            onPairingAsked: {
                panel.close();
                const settings = AppEntries.byId("kcm_bluetooth");
                if (settings)
                    surface.launcher.launch(settings);
                else
                    console.warn("ControlPanel: no System Settings page kcm_bluetooth to pair a device in");
            }
        }

        Messages {
            board: surface.notices
            onActed: panel.close()
        }
    }

    // KWin's rekta-fadeback, which holds the right edge of the primary screen for a finger that draws the panel in, and
    // three fingers swiping left or right on the touchpad; outside the rekta session nothing answers.
    FadeBackSignals {
        id: kwin

        handlers: ({
            edgeFingerMoved: distance => surface.drawIn(distance / panel.panelWidth),
            edgeFingerLetGo: () => panel.letGoIn(),
            touchpadLeft: progress => surface.drawIn(progress),
            touchpadLeftLetGo: () => panel.letGoIn(),
            touchpadRight: progress => panel.drawOut(progress),
            touchpadRightLetGo: () => panel.letGoOut(),
        })
    }

    PwObjectTracker {
        objects: surface.streams
    }

    GlobalShortcut {
        name: "controls"
        text: "Open the controls"
        keys: [Qt.MetaModifier | Qt.Key_A]
        onPressed: surface.toggle(surface.primaryScreen, 0, false)
    }

    GlobalShortcut {
        name: "notifications"
        text: "Open the notifications"
        keys: [Qt.MetaModifier | Qt.Key_N]
        onPressed: surface.toggle(surface.primaryScreen, 1, false)
    }

    IpcHandler {
        target: "panel"

        function toggle(): void {
            surface.toggle(surface.primaryScreen, 0, false);
        }

        function notifications(): void {
            surface.toggle(surface.primaryScreen, 1, false);
        }
    }

    DBus.DBusServiceWatcher {
        id: powerProfiles

        busType: DBus.BusType.System
        watchedService: "org.freedesktop.UPower.PowerProfiles"
    }

    DBus.DBusServiceWatcher {
        id: bluez

        busType: DBus.BusType.System
        watchedService: "org.bluez"
    }

    // How long "nicht stören" lasts outlives the shell, in its state directory (XDG base directories). Blocking, so a
    // restart shows it from the first frame.
    UserFile {
        id: quietFile

        path: `${Rules.stateDir(Quickshell.env("XDG_STATE_HOME"), Quickshell.env("HOME"))}/do-not-disturb.json`
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        onLoaded: controls.quiet.restore(text())
    }

    Connections {
        target: controls.quiet

        function onSavedChanged() {
            quietFile.setText(controls.quiet.saved);
        }
    }

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/kdeglobals`
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: controls.kdeglobals = text()
        onLoadFailed: controls.kdeglobals = ""
    }
}
