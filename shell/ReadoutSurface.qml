import QtQuick
import Quickshell
import Quickshell.Wayland
import Readout
import Rekta
import "services"

// The key readout alone, where the bar that carries it is out of sight under a full-screen window: along the bottom
// edge of one screen, above that window, and mapped only while the display shows. It takes no input and no keys, and no
// zone. Each screen has its own, as a surface that moves to another screen while shown comes back as a normal window. Not
// the namespace "on-screen-display": KWin's fading popups would fade it in a second time.
PanelWindow {
    id: host

    required property ShellScreen modelData
    required property ShellScreen primaryScreen
    required property KeyReadout readout
    required property Windows windows

    screen: modelData
    visible: modelData !== null && alone.mapped
    anchors.bottom: true
    implicitWidth: alone.implicitWidth
    implicitHeight: alone.implicitHeight
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Overlay
    // A deliberate deviation as in the bar: KWin's blur has its own strength. Only at rest: a region moving in the
    // window or out of it leaves KWin's blur an empty framebuffer.
    BackgroundEffect.blurRegion: BlurRegion {
        behind: alone.settled ? alone.glass : null
    }

    ReadoutAlone {
        id: alone

        anchors.fill: parent
        away: host.windows?.fullScreenOn(host.modelData) ?? false
    }

    ReadoutFeed {
        readout: host.readout
        display: alone
        screen: host.modelData
        primaryScreen: host.primaryScreen
    }
}
