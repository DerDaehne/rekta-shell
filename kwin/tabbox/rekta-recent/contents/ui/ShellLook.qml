import QtQuick
import Rekta
import RektaShell.DBus

// The rekta shell's look as it shows it, read from its rekta.State1 over the session bus: asked once loaded and whenever
// the shell takes its name, asked again on each PropertiesChanged that names a property of its look, so what KWin draws looks as the shell does. Without
// the shell, Rekta's preferences follow the system, as they do where nothing sets them.
QtObject {
    id: look

    readonly property string service: "rekta.Actions"
    readonly property string path: "/rekta/Actions"
    readonly property string interfaceName: "rekta.State1"
    // What the shell tells of its look; its other properties (what is open, the toast) leave the stack as it is.
    readonly property var lookProperties: ["Dark", "Dusk", "Black", "MoreContrast", "ReducedTransparency"]

    // The shell's look; null until it has told it.
    property var told: null

    readonly property DBusConnection bus: DBusConnection {
        onReceived: (sender, path, iface, member, args) => {
            if (member === "PropertiesChanged" && look.changesLook(args))
                look.ask();
            else if (args[0] === look.service)
                look.ownerChanged(args[2]);
        }
    }

    readonly property list<Binding> bindings: [
        Binding {
            target: Prefs
            property: "theme"
            value: look.told === null ? "system" : look.told.dusk ? "dusk" : look.told.dark ? "dark" : "light"
        },
        // Dusk shows the variant the system picks; the shell has picked it already.
        Binding {
            target: Prefs
            property: "systemColorScheme"
            value: look.told === null ? Application.styleHints.colorScheme : look.told.dark ? Qt.ColorScheme.Dark : Qt.ColorScheme.Light
        },
        Binding {
            target: Prefs
            property: "ground"
            value: look.told?.black ? "black" : "normal"
        },
        Binding {
            target: Prefs
            property: "contrast"
            value: look.told === null ? "system" : look.told.moreContrast ? "more" : "normal"
        },
        Binding {
            target: Prefs
            property: "transparency"
            value: look.told === null ? "system" : look.told.reducedTransparency ? "reduce" : "normal"
        }
    ]

    // From the properties the shell answered: only real booleans count, anything else is off.
    function take(values: var) {
        const flag = name => values !== null && typeof values === "object" && values[name] === true;
        told = {
            dark: flag("Dark"),
            dusk: flag("Dusk"),
            black: flag("Black"),
            moreContrast: flag("MoreContrast"),
            reducedTransparency: flag("ReducedTransparency")
        };
    }

    // Whether a PropertiesChanged of the shell's state names a property of the look, with its value or invalidated.
    function changesLook(args: var): bool {
        if (args[0] !== interfaceName)
            return false;
        const names = [...Object.keys(args[1] ?? {}), ...Array.from(args[2] ?? [])];
        return names.some(name => lookProperties.includes(name));
    }

    function ask() {
        bus.call(service, path, "org.freedesktop.DBus.Properties", "GetAll", [interfaceName], "s", (error, values) => {
            if (error === null)
                take(values[0]);
        });
    }

    function ownerChanged(owner: string) {
        if (owner === "")
            told = null;
        else
            ask();
    }

    Component.onCompleted: {
        // Only the name's owner is heard, so no other program on the bus can speak for the shell.
        bus.listen("org.freedesktop.DBus.Properties", "PropertiesChanged", service, path);
        bus.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
        ask();
    }
}
