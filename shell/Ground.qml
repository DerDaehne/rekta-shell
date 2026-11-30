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
    // Mapped once its picture is read or has failed, so the first frame the splash fades onto holds it (motion.md:124).
    visible: backdrop.settled || drawn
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

        // The screen's size, which the window has only once it is mapped.
        width: panel.modelData.width
        height: panel.modelData.height
        devicePixelRatio: panel.devicePixelRatio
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
