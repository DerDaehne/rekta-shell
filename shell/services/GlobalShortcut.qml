import QtQuick
import Quickshell
import org.kde.plasma.workspace.dbus as DBus
import RektaShell.DBus

// A global shortcut of the shell in KWin's kglobalaccel, component "rekta-shell". KWin holds the keys from the first
// registration until KWin itself ends, so they survive reloads and restarts of the shell. System Settings lists the
// shortcut and may give it other keys; those then win over the defaults given here.
// ponytail: only the calls (doRegister, setShortcut) go through plasma-workspace's DBus module, which reaches
// kglobalaccel's fixed name and path; the press comes in through the shell's own module. setShortcut(asaiu) is
// deprecated since KF 5.90, and its successor setShortcutKeys takes a(ai), which that module cannot send: the own
// module needs a(ai) once setShortcut goes.
Scope {
    id: shortcut

    required property string name
    required property string text
    // Qt key combinations: Qt.Key_Meta alone, or Qt.MetaModifier | Qt.Key_Tab.
    required property list<int> keys
    // Off, it leaves the keys to the programs; the ones the user chose stay kept in kglobalaccel.
    property bool enabled: true

    signal pressed

    readonly property string component: "rekta-shell"
    readonly property list<string> actionId: [component, name, component, text]

    function callKGlobalAccel(member: string, signature: string, args: list<var>) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.kglobalaccel",
            path: "/kglobalaccel",
            iface: "org.kde.KGlobalAccel",
            member: member,
            arguments: args,
            signature: signature
        });
    }

    // Register, give the defaults, then take the keys the user chose, if any.
    function take() {
        const isDefault = 8;
        const setPresent = 2;
        callKGlobalAccel("doRegister", "(as)", [actionId]);
        callKGlobalAccel("setShortcut", "(asaiu)", [actionId, keys, isDefault]);
        callKGlobalAccel("setShortcut", "(asaiu)", [actionId, keys, setPresent]);
    }

    // KWin may still hold them from before this start of the shell.
    function letGo() {
        callKGlobalAccel("setInactive", "(as)", [actionId]);
    }

    onEnabledChanged: enabled ? take() : letGo()
    Component.onCompleted: enabled ? take() : letGo()

    // Only the press: kglobalaccel also tells repeats and releases, which the shell never acts on.
    // The path is the component's name with every character outside [A-Za-z0-9_] as "_".
    DBusConnection {
        Component.onCompleted: listen("org.kde.kglobalaccel.Component", "globalShortcutPressed", "org.kde.kglobalaccel", "/component/rekta_shell")
        onReceived: (sender, path, interfaceName, member, args) => {
            if (args[1] === shortcut.name)
                shortcut.pressed();
        }
    }
}
