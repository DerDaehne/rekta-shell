import QtQuick
import RektaShell.DBus

// Whether the session is locked, as KDE's screen locker in KWin tells it.
QtObject {
    id: lock

    readonly property string service: "org.freedesktop.ScreenSaver"
    readonly property string path: "/ScreenSaver"
    property bool locked: false

    readonly property DBusConnection bus: DBusConnection {
        onReceived: (sender, path, iface, member, args) => lock.locked = args[0] === true
    }

    Component.onCompleted: {
        bus.listen(service, "ActiveChanged", service, path);
        bus.call(service, path, service, "GetActive", [], "", (error, values) => {
            if (!error)
                locked = values[0] === true;
        });
    }
}
