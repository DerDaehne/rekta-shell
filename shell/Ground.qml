import QtQuick
import Quickshell
import Quickshell.Wayland
import Rekta
import Settings

// The ground of one screen, the one surface below every window: plain bg, the echo or the picture sky, as the setting
// "background" says, and no input.
PanelWindow {
    id: panel

    required property ShellScreen modelData
    required property Layers settings
    required property Sky sky
    // Its first frame is out: the splash may fade onto it.
    property bool drawn: false
    readonly property string ground: settings.value("background")

    screen: modelData
    visible: false

    // Mapped once its picture first stands or has failed, so the first frame the splash fades onto holds it
    // (motion.md:124), and from then on: unmapped, Qt Wayland falls back to the screen's whole-number scale, and the
    // picture would be read and the window unmapped again on every map.
    Binding on visible {
        when: backdrop.settled
        value: true
        restoreMode: Binding.RestoreNone
    }
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    color: "transparent"
    mask: Region {}
    // Not "desktop": KWin lists that type among the windows to switch between.
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Background

    Backdrop {
        id: backdrop

        // The screen's size and ratio, which the window has only once it is mapped: Quickshell says when the window's
        // ratio changes, not when its screen's arrives before that. An unplugged screen is gone before its ground.
        width: panel.modelData?.width ?? 0
        height: panel.modelData?.height ?? 0
        devicePixelRatio: panel.visible ? panel.devicePixelRatio : panel.modelData?.devicePixelRatio ?? 1
        solid: panel.ground !== "rekta"
        picture: panel.ground === "sky" ? panel.sky.url : ""
        pictureSize: panel.sky.size
        onPictureStatusChanged: {
            if (pictureStatus === Image.Error)
                panel.sky.report(`${picture} cannot be read`);
        }
    }

    Connections {
        target: panel.contentItem.Window.window
        enabled: !panel.drawn

        function onFrameSwapped() {
            panel.drawn = true;
        }
    }
}
