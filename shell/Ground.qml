import QtQuick
import Quickshell
import Quickshell.Wayland
import Rekta
import Settings

// The ground of one screen, the one surface below every window: plain bg, the echo, the picture sky or the person's own
// picture, as the setting "background" says, and no input.
PanelWindow {
    id: panel

    required property ShellScreen modelData
    required property Layers settings
    required property Sky sky
    required property OwnPicture own
    // Its first frame is out: the splash may fade onto it.
    property bool drawn: false
    readonly property string ground: settings.value("background")
    // The picture the ground shows, null for none.
    readonly property var picture: ground === "sky" ? sky : ground === "picture" ? own : null
    // The shell has finished starting: a ground made while it starts can see the own picture's values before they hold.
    property bool started: false
    // The picture was waited for as long as it may hold the shell back; the ground maps with bg, the picture follows if it comes.
    property bool waitedOut: false
    // Reading and decoding a picture takes a second at most; a longer wait is a share that hangs, which must not keep the splash up.
    readonly property int readWait: 5000

    screen: modelData
    visible: false
    Component.onCompleted: Qt.callLater(() => started = true)

    // Mapped once its picture first stands or has failed, so the first frame the splash fades onto holds it
    // (motion.md:125), and from then on: unmapped, Qt Wayland falls back to the screen's whole-number scale, and the
    // picture would be read and the window unmapped again on every map.
    Binding on visible {
        when: panel.started && (backdrop.settled || panel.waitedOut)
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

    Timer {
        running: panel.started && !panel.visible
        interval: panel.readWait
        onTriggered: panel.waitedOut = true
    }

    Backdrop {
        id: backdrop

        // The screen's size and ratio, which the window has only once it is mapped: Quickshell says when the window's
        // ratio changes, not when its screen's arrives before that. An unplugged screen is gone before its ground.
        width: panel.modelData?.width ?? 0
        height: panel.modelData?.height ?? 0
        devicePixelRatio: panel.visible ? panel.devicePixelRatio : panel.modelData?.devicePixelRatio ?? 1
        solid: panel.ground !== "rekta"
        picture: panel.picture?.url ?? ""
        pictureSize: panel.picture?.size ?? Qt.size(0, 0)
        pictureTurned: panel.picture === panel.own && panel.own.turned
        onPictureStatusChanged: {
            if (pictureStatus !== Image.Error)
                return;
            if (panel.picture === panel.sky)
                panel.sky.report(`${picture} cannot be read`);
            else
                panel.own.report("its picture cannot be read");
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
