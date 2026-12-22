pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import RektaShell.DBus

// The machine's processor, memory, graphics and temperature as ksystemstats measures them, one sample per `interval`
// while `watching` and none otherwise. ksystemstats keeps a client until its bus connection closes and then quits once
// it was the last, so a look has a bus connection of its own (SystemLook) that exists while somebody watches: with
// nobody watching ksystemstats is not started by us and does not keep running for us. Each quantity is `available` once
// it holds a measured figure and says why while it does not. A quantity keeps its `series` between looks, so after a
// pause the series holds a gap it does not show.
Scope {
    id: stats

    property bool watching: false
    // Milliseconds between two samples. ksystemstats measures every half second, and the first figures a new client gets
    // are not measured yet (temperature 0, processor its average since boot): keep this above that half second.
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
    // Whether figures are coming in. The first sample is taken an interval after the first frame, whose figures the
    // daemon's next ones have replaced by then.
    property bool sampling: false

    readonly property Timer sampler: Timer {
        interval: stats.interval
        repeat: true
        running: stats.sampling
        onTriggered: stats.quantities.forEach(quantity => quantity.sample())
    }

    component Quantity: QtObject {
        id: quantity

        // ksystemstats' name of the sensor and what its figure is multiplied by (a percentage becomes a share).
        required property string sensorId
        property real scale: 1
        property real value: 0
        property bool available: false
        property string reason: "Not read: nothing is watching."
        property var series: []
        // Whether frames are expected, and the last figure that came; ksystemstats sends a sensor only when its figure
        // changed, so a sample takes the same one again when none came.
        property bool subscribed: false
        property var latest: undefined

        function forget(): void {
            subscribed = false;
            latest = undefined;
            available = false;
        }

        function ask(): void {
            forget();
            reason = "Waiting for ksystemstats.";
        }

        function unavailable(why: string): void {
            forget();
            reason = why;
        }

        function sample(): void {
            if (latest === undefined)
                return;
            available = true;
            reason = "";
            value = latest;
            series = series.concat([value]).slice(-stats.sampleCount);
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
        // Calls the daemon has not answered. `sensors` starts it, but only `subscribe` makes this connection a client,
        // and a client that leaves is what makes it quit: an ended look stays until then.
        property int unanswered: 0
        property bool ended: false

        readonly property DBusConnection bus: DBusConnection {
            onReceived: (sender, path, iface, member, args) => look.heard(member, args)
        }

        function begin(): void {
            bus.listen(iface, "newSensorData", service, path);
            bus.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
            ask();
        }

        // Asks which of the sensors the machine has, subscribes to those and leaves the others unavailable. An ended
        // look goes through the same calls without touching a quantity.
        function ask(): void {
            const ids = stats.quantities.map(quantity => quantity.sensorId);
            if (stats.look === look)
                stats.quantities.forEach(quantity => quantity.ask());
            asking = true;
            ++unanswered;
            bus.call(service, path, iface, "sensors", [ids], "as", (error, values) => {
                asking = false;
                if (error)
                    failed(stats.quantities, "ksystemstats is not running or did not answer.");
                else
                    subscribe(Object.keys(values[0] ?? {}));
            });
        }

        // Subscribes even to nothing: a daemon that was never given a client does not quit.
        function subscribe(present: var): void {
            const found = stats.quantities.filter(quantity => present.includes(quantity.sensorId));
            if (stats.look === look) {
                for (const quantity of stats.quantities) {
                    if (found.includes(quantity))
                        quantity.subscribed = true;
                    else
                        quantity.unavailable("This machine has no such sensor.");
                }
            }
            bus.call(service, path, iface, "subscribe", [found.map(quantity => quantity.sensorId)], "as", error => {
                if (error)
                    failed(found, "ksystemstats did not take the subscription.");
                else
                    answered();
            });
        }

        function failed(quantities: var, why: string): void {
            if (stats.look === look)
                quantities.forEach(quantity => quantity.unavailable(why));
            answered();
        }

        function answered(): void {
            --unanswered;
            if (ended && unanswered === 0)
                destroy();
        }

        // Closing the connection, with this object, is what lets ksystemstats forget the client.
        function leave(): void {
            ended = true;
            if (unanswered === 0)
                destroy();
        }

        function heard(member: string, args: var): void {
            // An ended look still hears what was on its way.
            if (stats.look !== look)
                return;
            if (member === "NameOwnerChanged")
                ownerChanged(args[0], args[2]);
            else if (member === "newSensorData")
                frame(args[0]);
        }

        // The daemon left: nothing more will come. The daemon came, or came back with no client of ours: ask again.
        function ownerChanged(name: string, owner: string): void {
            if (name !== service)
                return;
            stats.sampling = false;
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
            if (!quantity?.subscribed)
                return;
            quantity.latest = figure * quantity.scale;
            stats.sampling = true;
        }
    }

    function begin(): void {
        look = lookComponent.createObject(stats);
        look.begin();
    }

    function end(): void {
        sampling = false;
        look?.leave();
        look = null;
    }

    onWatchingChanged: {
        if (watching)
            begin();
        else
            end();
    }

    Component.onCompleted: {
        if (watching && !look)
            begin();
    }

    Component {
        id: lookComponent

        SystemLook {}
    }
}
