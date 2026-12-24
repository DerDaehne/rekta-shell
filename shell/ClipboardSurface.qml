pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Clip
import Rekta
import RektaShell.Apps
import "services"

// The clipboard history's surface on Meta+V: the whole primary screen above every window and the bar, transparent but for
// the palette, so a press beside it reaches no program. It is built as it opens and gone once it closes, and holds the
// keyboard meanwhile; KWin's fade-back then gives that back to the window that had it. Namespace "dock" for the reasons
// the session banner's surface gives for its "DOCK"; it neither shades nor blurs, as a palette is no sheet.
// Meta+V is the shell's only while a history is kept: otherwise it takes the keys from no program.
Scope {
    id: surface

    required property Clipboard history
    required property Toaster toaster
    required property Launcher launcher
    required property ShellScreen primaryScreen
    // The session is locked: nothing opens, and what is open goes.
    required property bool locked
    // A sheet holds the keyboard; it is modal, so nothing opens over it.
    required property bool sheetOpen
    readonly property bool open: loader.active
    readonly property bool hasKeyboard: palette?.Window.active ?? false
    // While it is open.
    property ClipPalette palette: null

    // About to open, so whatever holds the keyboard gives way.
    signal opening
    // The surface is off the screen, so the keyboard is free.
    signal closed
    // An entry was copied back, and the palette has gone.
    signal copied

    function show() {
        if (open || locked || sheetOpen || primaryScreen === null)
            return;
        opening();
        loader.active = true;
    }

    function hide() {
        palette?.close();
    }

    function toggle() {
        if (open)
            hide();
        else
            show();
    }

    function programName(id: string): string {
        if (id === "")
            return "";
        return (AppEntries.byId(id) ?? AppEntries.byWindowClass(id))?.name ?? id;
    }

    function openSettings() {
        const settings = AppEntries.byId("rekta-settings");
        if (settings)
            launcher.launch(settings);
    }

    // Later: the key or press that closed it is still on its way through the window.
    function end() {
        Qt.callLater(() => {
            const parting = palette.parting;
            const endedCopied = palette.endedCopied;
            palette = null;
            loader.active = false;
            if (endedCopied)
                copied();
            // Building a toast takes some frames, which would keep the keyboard from the program.
            if (parting)
                Qt.callLater(() => toaster.show(parting.text, parting.options));
        });
    }

    // Another surface of the shell took the keyboard: without it the palette would stand dead and hold every press.
    onHasKeyboardChanged: {
        if (!hasKeyboard)
            hide();
    }
    onLockedChanged: {
        if (locked)
            hide();
    }
    onPrimaryScreenChanged: {
        if (primaryScreen === null)
            hide();
    }

    GlobalShortcut {
        name: "clipboard"
        text: "Open the clipboard history"
        keys: [Qt.MetaModifier | Qt.Key_V]
        enabled: surface.history.enabled
        onPressed: {
            KeyboardHand.led();
            surface.toggle();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            surface.toggle();
        }
    }

    LazyLoader {
        id: loader

        PanelWindow {
            screen: surface.primaryScreen
            anchors.left: true
            anchors.right: true
            anchors.top: true
            anchors.bottom: true
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "dock"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            // The loader deletes the window later than it lets go of it, and only then does KWin hand the keyboard on.
            Component.onDestruction: Qt.callLater(surface.closed)

            ClipPalette {
                id: clips

                anchors.fill: parent
                focus: true
                history: surface.history
                toastEdge: surface.toaster.trailingEdge
                programName: surface.programName
                Component.onCompleted: {
                    surface.palette = clips;
                    show();
                }
                onClosed: surface.end()
                onSettingsAsked: surface.openSettings()
            }
        }
    }
}
