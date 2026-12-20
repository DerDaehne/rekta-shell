pragma ComponentBehavior: Bound

import QtQuick
import RektaShell.DBus

// The VPN connections NetworkManager has active, in its order, as `rows` of path, name and waiting (still being set up).
// It reads them from the bus only while `watching`: the bus connection, with the subscriptions on the manager and on each
// connection's object, exists only then, so a closed level costs the shell no wake-up. A connection is a VPN when it says
// so (`Vpn`, as a plugin's are) or is a WireGuard one, which NetworkManager runs as a device and does not call a VPN.
// Read from NetworkManager 1.58 in a VM: a WireGuard connection has Type "wireguard", Vpn false and State 1 while it is
// set up, 2 once it is up; a wired one has Type "802-3-ethernet", Vpn false and State 2. Only a connection that is set up or
// up has a row.
QtObject {
    id: vpn

    property bool watching: false
    // The bus NetworkManager is on; a test puts it on a bus of its own.
    property int bus: DBusConnection.System
    readonly property var rows: instance?.rows ?? []
    // Made and destroyed by hand: a Loader invalidates the context of what it loads at once, and an answer still on its
    // way would run its callback in it.
    property var instance: null

    onWatchingChanged: follow()
    Component.onCompleted: follow()

    function follow() {
        instance?.destroy();
        instance = watching ? readerComponent.createObject(vpn) : null;
    }

    readonly property Component readerComponent: Component {
        QtObject {
            id: reader

            readonly property string service: "org.freedesktop.NetworkManager"
            readonly property string managerPath: "/org/freedesktop/NetworkManager"
            readonly property string managerInterface: "org.freedesktop.NetworkManager"
            readonly property string activeInterface: "org.freedesktop.NetworkManager.Connection.Active"
            readonly property string propertiesInterface: "org.freedesktop.DBus.Properties"
            // NetworkManager's NMActiveConnectionState.
            readonly property int activating: 1
            readonly property int activated: 2
            // What a manager that lists more is not asked about, and the longest name that is looked at.
            readonly property int limit: 32
            readonly property int nameLength: 256
            readonly property var objectPath: /^\/(?:[A-Za-z0-9_]+(?:\/[A-Za-z0-9_]+)*)?$/

            property var rows: []

            readonly property DBusConnection connection: DBusConnection {
                bus: vpn.bus

                onReceived: (sender, path, interfaceName, member, args) => reader.heard(path, member, args)
            }

            // The state of a connection, the list of them or the manager itself changed: the list is read afresh. A manager that
            // has left is not asked, as a call to its name would start it again; its rows go.
            function heard(path: string, member: string, args: var) {
                if (member === "NameOwnerChanged") {
                    ownerChanged(args[0], args[2]);
                    return;
                }
                const changed = typeof args[1] === "object" && args[1] !== null ? args[1] : {};
                if (path === managerPath ? "ActiveConnections" in changed : "State" in changed)
                    refresh();
            }

            function ownerChanged(name: string, owner: string) {
                if (name !== service)
                    return;
                if (owner === "")
                    rows = [];
                else
                    refresh();
            }

            // ponytail: the answers of an older read that are still on their way can land after an empty list of a newer one and
            // show a row that has ended; NetworkManager lists a connection until it has ended, so it does not show. A counter of
            // the reads, published only by the newest, closes it.
            function refresh() {
                connection.call(service, managerPath, propertiesInterface, "Get", [managerInterface, "ActiveConnections"], "ss", (error, values) => {
                    load(error ? [] : pathsOf(values[0]));
                });
            }

            // D-Bus delivers a list as a sequence, which Array.isArray does not take for an array. Only an object path is read: a
            // call to anything else makes Qt write the manager's own text, as long as it is, into the log.
            function pathsOf(value: var): var {
                const count = Math.min(Number(value?.length) || 0, limit);
                return Array.from({ length: count }, (_, index) => value[index]).filter(path => typeof path === "string" && objectPath.test(path));
            }

            function load(paths: var) {
                const found = paths.map(() => null);
                let pending = paths.length;
                if (pending === 0)
                    rows = [];
                paths.forEach((path, index) => connection.call(service, path, propertiesInterface, "GetAll", [activeInterface], "s", (error, values) => {
                    found[index] = error ? null : vpnOf(path, values[0]);
                    if (--pending === 0)
                        publish(found.filter(entry => entry !== null));
                }));
            }

            // The connection as a VPN, or null; whatever the manager says is checked, not trusted.
            function vpnOf(path: string, properties: var): var {
                const isVpn = properties?.Vpn === true || properties?.Type === "wireguard";
                if (!isVpn || typeof properties.Id !== "string")
                    return null;
                return {
                    path,
                    name: properties.Id.slice(0, nameLength),
                    state: properties.State
                };
            }

            function publish(vpns: var) {
                vpns.forEach(entry => connection.listen(propertiesInterface, "PropertiesChanged", service, entry.path));
                rows = vpns.filter(entry => entry.state === activating || entry.state === activated).map(entry => ({
                            path: entry.path,
                            name: entry.name,
                            waiting: entry.state === activating
                        }));
            }

            Component.onCompleted: {
                connection.listen(propertiesInterface, "PropertiesChanged", service, managerPath);
                connection.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
                refresh();
            }
        }
    }
}
