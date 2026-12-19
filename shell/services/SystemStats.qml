pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// The machine's processor, memory, graphics and temperature as ksystemstats measures them, one sample per `interval`
// while `watching` and none otherwise: the sensors exist only then (see SystemSensors), so ksystemstats is not even
// started while nobody looks. Each quantity says whether it is `available` and, when it is not, why. A quantity keeps
// its `series` between looks, so after a pause the series holds a gap it does not show.
// ponytail: whether ksystemstats answers is told only by a sensor's status, so a daemon that stops during a look leaves
// the last values standing; the next look makes new sensors, which start unavailable, and finds out.
Scope {
    id: stats

    property bool watching: false
    // Milliseconds between two samples; ksystemstats itself measures every half second.
    property int interval: 1000
    readonly property int sampleCount: 24

    readonly property Quantity processor: Quantity {}
    readonly property Quantity memory: Quantity {}
    readonly property Quantity graphics: Quantity {}
    readonly property Quantity temperature: Quantity {}

    // The sensor module is looked for once; a shell that lacks it stays without values until it is restarted.
    property bool moduleMissing: false
    readonly property string unavailableReason: {
        if (moduleMissing)
            return "The sensor module of KDE's libksysguard is not installed.";
        if (sensors.status === Loader.Ready)
            return "ksystemstats gives no value for this: it is not running or this machine has no such sensor.";
        return "Not read: nothing is watching.";
    }

    function markModuleMissing(): void {
        moduleMissing = true;
    }

    component Quantity: QtObject {
        id: quantity

        property real value: 0
        property bool available: false
        readonly property string reason: available ? "" : stats.unavailableReason
        property var series: []

        function take(sample: real): void {
            value = sample;
            series = series.concat([sample]).slice(-stats.sampleCount);
        }
    }

    Loader {
        id: sensors

        active: stats.watching && !stats.moduleMissing
        // Turning `active` off inside the load that failed is a binding loop, so it waits for the next turn.
        onStatusChanged: {
            if (status === Loader.Error)
                Qt.callLater(stats.markModuleMissing);
        }
        Component.onCompleted: setSource("SystemSensors.qml", {
            stats: stats
        })
    }
}
