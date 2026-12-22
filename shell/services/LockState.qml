import QtQuick
import RektaShell.DBus

// Whether the session is locked, as KDE's screen locker in KWin tells it.
QtObject {
    id: lock

    readonly property string service: "org.freedesktop.ScreenSaver"
    readonly property string path: "/ScreenSaver"
    property bool locked: false

    readonly property DBusConnection bus: DBusConnection {
        onReceived: (sender, path, iface, member, args) => lock.heard(member, args)
    }

    function heard(member: string, args: var) {
        if (member === "ActiveChanged")
            locked = args[0] === true;
        else if (args[0] === service)
            ownerChanged(args[2]);
    }

    // A locker that has gone locks nothing; asking it then could start one.
    function ownerChanged(owner: string) {
        if (owner === "")
            locked = false;
        else
            refresh();
    }

    function refresh() {
        bus.call(service, path, service, "GetActive", [], "", (error, values) => locked = values[0] === true);
    }

    Component.onCompleted: {
        bus.listen(service, "ActiveChanged", service, path);
        bus.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
        refresh();
    }
}
