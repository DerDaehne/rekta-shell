pragma ComponentBehavior: Bound

import QtQuick
import org.kde.ksysguard.sensors as Sensors

// The four sensors of SystemStats, the only file that imports the module of libksysguard: SystemStats loads this file
// while somebody watches and drops it afterwards, which unsubscribes every sensor, and a missing module only keeps it
// from loading.
QtObject {
    id: sensors

    required property var stats

    // A sensor that hands its samples to a quantity, `scale` times what ksystemstats reports (a percentage as a share).
    component Reading: Sensors.Sensor {
        id: reading

        required property var quantity
        property real scale: 1
        property int seenStatus: Sensors.Sensor.Status.Unknown
        property bool answered: false
        property double lastTaken: 0

        onStatusChanged: quantity.available = status === Sensors.Sensor.Status.Ready
        onValueChanged: {
            if (status !== seenStatus) {
                // Sensor repeats its value whenever its status changes, with a default before the first value came.
                seenStatus = status;
                return;
            }
            if (status !== Sensors.Sensor.Status.Ready || typeof value !== "number")
                return;
            if (!answered) {
                // The answer to the read made when the sensor subscribed comes from before ksystemstats measured for us.
                answered = true;
                return;
            }
            takeIfDue();
        }

        // ksystemstats measures every half second; a sample is taken when almost one interval has passed.
        function takeIfDue(): void {
            const now = Date.now();
            if (now - lastTaken < 0.9 * sensors.stats.interval)
                return;
            lastTaken = now;
            quantity.take(value * scale);
        }
    }

    readonly property Reading processor: Reading {
        sensorId: "cpu/all/usage"
        quantity: sensors.stats.processor
        scale: 0.01
    }
    readonly property Reading memory: Reading {
        sensorId: "memory/physical/usedPercent"
        quantity: sensors.stats.memory
        scale: 0.01
    }
    readonly property Reading graphics: Reading {
        sensorId: "gpu/gpu0/usage"
        quantity: sensors.stats.graphics
        scale: 0.01
    }
    readonly property Reading temperature: Reading {
        sensorId: "cpu/all/averageTemperature"
        quantity: sensors.stats.temperature
    }
}
