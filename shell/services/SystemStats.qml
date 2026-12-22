pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import RektaShell.DBus

// The machine's processor, memory, graphics and temperature as ksystemstats measures them, one sample per `interval`
// while `watching` and none otherwise. ksystemstats keeps a client until its bus connection closes and then quits once
// it was the last, so a look has a bus connection of its own (SystemLook) that exists only while somebody watches: with
// nobody watching ksystemstats is not started by us and does not keep running for us. Each quantity says whether it is
// `available` and, when it is not, why. A quantity keeps its `series` between looks, so after a pause the series
// holds a gap it does not show.
Scope {
    id: stats

    property bool watching: false
    // Milliseconds between two samples; ksystemstats itself measures every half second.
    property int interval: 1000
    readonly property int sampleCount: 24

    readonly property Quantity processor: Quantity {
        sensorId: "cpu/all/usage"
        scale: 0.01
    }
    readonly property Quantity memory: Quantity {
        sensorId: "memory/physical/usedPercent"
        scale: 0.01
    }
    readonly property Quantity graphics: Quantity {
        sensorId: "gpu/gpu0/usage"
        scale: 0.01
    }
    readonly property Quantity temperature: Quantity {
        sensorId: "cpu/all/averageTemperature"
    }
    readonly property list<Quantity> quantities: [processor, memory, graphics, temperature]

    // The look that is on now, or null.
    property SystemLook look: null

    component Quantity: QtObject {
        id: quantity

        // ksystemstats' name of the sensor and what its figure is multiplied by (a percentage becomes a share).
        required property string sensorId
        property real scale: 1
        property real value: 0
        property bool available: false
        property string reason: "Not read: nothing is watching."
        property var series: []
        property double lastTaken: 0
        // The last figure that came; ksystemstats sends a sensor only when its figure changed, so `again` takes it
        // once more each interval that brings none.
        property real latest: 0
        readonly property Timer again: Timer {
            interval: stats.interval
            onTriggered: quantity.take()
        }

        function ask(): void {
            again.stop();
            available = false;
            reason = "Waiting for ksystemstats.";
        }

        function unavailable(why: string): void {
            again.stop();
            available = false;
            reason = why;
        }

        function ready(): void {
            available = true;
            reason = "";
        }

        // One sample when almost an interval has passed since the last; ksystemstats sends every half second.
        function offer(figure: real): void {
            latest = figure * scale;
            if (Date.now() - lastTaken >= 0.9 * stats.interval)
                take();
        }

        function take(): void {
            lastTaken = Date.now();
            value = latest;
            series = series.concat([value]).slice(-stats.sampleCount);
            if (stats.interval > 0)
                again.restart();
        }
    }

    component SystemLook: QtObject {
        id: look

        // Frames that name more sensors than this are cut off: it asks for four.
        readonly property int maxEntries: 16
        readonly property string service: "org.kde.ksystemstats1"
        readonly property string path: "/org/kde/ksystemstats1"
        readonly property string iface: "org.kde.ksystemstats1"
        property bool asking: false

        readonly property DBusConnection bus: DBusConnection {
            onReceived: (sender, path, iface, member, args) => look.heard(member, args)
        }

        function begin(): void {
            bus.listen(iface, "newSensorData", service, path);
            bus.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
            ask();
        }

        // Asks which of the sensors the machine has, subscribes to those and leaves the others unavailable.
        function ask(): void {
            const ids = stats.quantities.map(quantity => quantity.sensorId);
            stats.quantities.forEach(quantity => quantity.ask());
            asking = true;
            bus.call(service, path, iface, "sensors", [ids], "as", (error, values) => {
                asking = false;
                if (error)
                    stats.quantities.forEach(quantity => quantity.unavailable("ksystemstats is not running or did not answer."));
                else
                    subscribe(Object.keys(values[0] ?? {}));
            });
        }

        function subscribe(present: var): void {
            const found = stats.quantities.filter(quantity => present.includes(quantity.sensorId));
            for (const quantity of stats.quantities.filter(quantity => !found.includes(quantity)))
                quantity.unavailable("This machine has no such sensor.");
            if (found.length === 0)
                return;
            bus.call(service, path, iface, "subscribe", [found.map(quantity => quantity.sensorId)], "as", error => {
                for (const quantity of found) {
                    if (error)
                        quantity.unavailable("ksystemstats did not take the subscription.");
                    else
                        quantity.ready();
                }
            });
        }

        function heard(member: string, args: var): void {
            if (member === "NameOwnerChanged")
                ownerChanged(args[0], args[2]);
            else if (member === "newSensorData")
                frame(args[0]);
        }

        // The daemon left: nothing more will come. The daemon came, or came back with no client of ours: ask again.
        function ownerChanged(name: string, owner: string): void {
            if (name !== service)
                return;
            if (owner === "")
                stats.quantities.forEach(quantity => quantity.unavailable("ksystemstats is not running or did not answer."));
            else if (!asking)
                ask();
        }

        // A frame is a list of (sensor, value); only numbers of the sensors asked for are samples.
        function frame(entries: var): void {
            const count = Math.min(entries?.length ?? 0, maxEntries);
            for (let at = 0; at < count; ++at)
                take(entries[at]);
        }

        function take(entry: var): void {
            const figure = entry?.[1];
            if (!Number.isFinite(figure))
                return;
            const quantity = stats.quantities.find(candidate => candidate.sensorId === entry[0]);
            if (quantity?.available)
                quantity.offer(figure);
        }
    }

    function begin(): void {
        look = lookComponent.createObject(stats);
        look.begin();
    }

    // The look's connection closes with it, which is what lets ksystemstats forget this client.
    function end(): void {
        look?.destroy();
        look = null;
        for (const quantity of quantities)
            quantity.again.stop();
    }

    onWatchingChanged: {
        if (watching)
            begin();
        else
            end();
    }

    Component.onCompleted: {
        if (watching)
            begin();
    }

    Component {
        id: lookComponent

        SystemLook {}
    }
}
