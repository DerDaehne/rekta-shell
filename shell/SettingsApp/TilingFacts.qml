import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import RektaShell.DBus
import Settings
import Start

// What the machine says about tiling, for the place "fenster"; it reads the person's kwinrc and never writes it.
Scope {
    id: facts

    readonly property bool installed: located("kwin/scripts/krohnkite/metadata.json") !== ""
    readonly property string kwinrc: ownFile.text()
    readonly property string option: optionFile.text()
    readonly property bool inRekta: Quickshell.env("XDG_SESSION_DESKTOP") === "rekta"
    property string shortcut

    // The path of a file on the data path, ~/.local/share included, or "".
    function located(name: string): string {
        return decodeURIComponent(StandardPaths.locate(StandardPaths.GenericDataLocation, name).toString().replace(/^file:\/\//, ""));
    }

    // Read again whenever the window comes forward, as the person may just have changed the key.
    function readShortcut() {
        bus.call("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", "shortcutKeys", [["rekta-shell", "tiling", "", ""]], "as", (error, values) => {
            facts.shortcut = error ? "" : Rules.keyText(values);
        });
    }

    UserFile {
        id: ownFile

        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/kwinrc`
        blockLoading: true
    }

    // What the tiling option puts beneath the person's kwinrc in the rekta session (libexec/rekta-kwin).
    FileView {
        id: optionFile

        path: facts.located("rekta-kwin/kwin-tiling/kwinrc")
        blockLoading: true
        printErrors: false
    }

    DBusConnection {
        id: bus
    }

    Component.onCompleted: readShortcut()
}
