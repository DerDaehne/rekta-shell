import QtQuick
import QtTest
import DBusCounterpart
import "../shell/services"

TestCase {
    id: testCase

    name: "SystemStats"

    readonly property var ids: ({
            processor: "cpu/all/usage",
            memory: "memory/physical/usedPercent",
            graphics: "gpu/gpu0/usage",
            temperature: "cpu/all/averageTemperature"
        })
    readonly property var quantityNames: Object.keys(ids)
    readonly property string absentReason: "ksystemstats is not running or did not answer."

    // ksystemstats as a stand-in on the private bus; a test that needs it absent stops it.
    FakeSystemStats {
        id: daemon
    }

    Component {
        id: statsComponent

        // One sample per value the daemon sends, however quickly they come.
        SystemStats {
            interval: 0
        }
    }

    function stats(watching) {
        const created = createTemporaryObject(statsComponent, testCase);
        created.watching = watching;
        return created;
    }

    // Watches until every quantity is available, which is after the daemon took the subscription.
    function watch() {
        const created = stats(true);
        for (const name of quantityNames)
            tryCompare(created[name], "available", true, 5000, name);
        return created;
    }

    function unwatch(created) {
        created.watching = false;
        tryCompare(daemon, "clients", 0);
    }

    function init() {
        daemon.running = true;
        daemon.refusing = false;
        daemon.addSensor("cpu/all/usage", "Total Usage", 1002, 0, 100);
        daemon.addSensor("memory/physical/usedPercent", "Used Physical Memory Percentage", 1002, 0, 100);
        daemon.addSensor("gpu/gpu0/usage", "Graphics Usage", 1002, 0, 100);
        daemon.addSensor("cpu/all/averageTemperature", "Average CPU Temperature", 1000, 0, 0);
        daemon.forget();
    }

    function test_nothing_reaches_the_daemon_until_the_service_watches() {
        const idle = stats(false);
        const watching = watch();
        // The idle one made its first call before the watching one was answered: its calls would stand beside these two.
        compare(daemon.calls, 2, "sensors and subscribe of the one that watches");
        compare(daemon.clients, 1);
        compare(idle.processor.available, false);
        compare(idle.processor.reason, "Not read: nothing is watching.");
    }

    function test_when_a_look_ends_its_connection_leaves_the_bus_and_the_next_look_has_a_new_one() {
        const created = watch();
        compare(daemon.clients, 1);
        compare(daemon.departures, 0);
        created.watching = false;
        tryCompare(daemon, "departures", 1);
        compare(daemon.clients, 0);
        compare(daemon.subscribed.length, 0);
        created.watching = true;
        tryCompare(daemon, "clients", 1);
        unwatch(created);
        compare(daemon.departures, 2);
        compare(daemon.subscribeCalls(ids.processor), 2);
        compare(daemon.unsubscribeCalls(ids.processor), 0, "the closing connection is all the daemon needs");
    }

    function test_a_service_that_ends_with_its_look_open_takes_the_connection_with_it() {
        const created = watch();
        created.destroy();
        tryCompare(daemon, "clients", 0);
    }

    function test_the_look_asks_for_the_four_sensors_and_subscribes_to_exactly_those() {
        const created = watch();
        compare(daemon.subscribed.slice().sort(), Object.values(ids).sort());
        unwatch(created);
    }

    function test_a_new_look_starts_unknown_even_when_the_last_one_found_the_daemon() {
        const created = watch();
        unwatch(created);
        compare(created.processor.available, true, "after the look the last state stands");
        created.watching = true;
        compare(created.processor.available, false);
        compare(created.processor.reason, "Waiting for ksystemstats.");
        tryCompare(created.processor, "available", true);
        unwatch(created);
    }

    function test_a_value_before_the_first_frame_is_none_and_the_first_frame_is_a_sample() {
        const created = watch();
        compare(created.processor.series.length, 0);
        compare(created.processor.value, 0);
        daemon.send(ids.processor, 10);
        tryVerify(() => created.processor.series.length === 1);
        unwatch(created);
    }

    function test_the_quantities_are_shares_from_0_to_1_and_the_temperature_is_degrees() {
        const created = watch();
        daemon.send(ids.processor, 42);
        daemon.send(ids.memory, 63);
        daemon.send(ids.graphics, 100);
        daemon.send(ids.temperature, 66.5);
        tryCompare(created.processor, "value", 0.42);
        tryCompare(created.memory, "value", 0.63);
        tryCompare(created.graphics, "value", 1);
        tryCompare(created.temperature, "value", 66.5);
        unwatch(created);
    }

    function test_the_series_keeps_the_last_24_samples_and_drops_the_oldest() {
        const created = watch();
        for (let percent = 1; percent <= 30; ++percent)
            daemon.send(ids.processor, percent);
        tryVerify(() => created.processor.value === 0.3);
        compare(created.processor.series.length, 24);
        compare(created.processor.series[0], 0.07);
        compare(created.processor.series[23], 0.3);
        compare(created.memory.series.length, 0, "another quantity keeps its own series");
        unwatch(created);
    }

    function test_samples_come_once_per_interval_however_often_the_daemon_sends() {
        const created = watch();
        created.interval = 60000;
        daemon.send(ids.processor, 10);
        daemon.send(ids.processor, 20);
        daemon.send(ids.processor, 30);
        daemon.send(ids.memory, 50);
        tryCompare(created.memory, "value", 0.5);
        compare(created.processor.series.length, 1);
        compare(created.processor.series[0], 0.1);
        unwatch(created);
    }

    // ksystemstats sends a sensor only when its figure changed.
    function test_a_value_that_does_not_change_is_sampled_again_each_interval_until_the_look_ends() {
        const created = watch();
        created.interval = 20;
        daemon.send(ids.temperature, 40);
        tryVerify(() => created.temperature.series.length >= 3);
        compare(created.temperature.series.slice(0, 3), [40, 40, 40]);
        compare(created.processor.series.length, 0, "no sample before a first value");
        unwatch(created);
        const taken = created.temperature.series.length;
        wait(100);
        compare(created.temperature.series.length, taken);
    }

    function test_a_value_is_not_sampled_again_once_the_daemon_left() {
        const created = watch();
        created.interval = 20;
        daemon.send(ids.temperature, 40);
        tryVerify(() => created.temperature.series.length >= 2);
        daemon.running = false;
        tryCompare(created.temperature, "available", false);
        const taken = created.temperature.series.length;
        wait(100);
        compare(created.temperature.series.length, taken);
    }

    function test_a_quantity_the_machine_lacks_is_unavailable_alone() {
        daemon.removeSensor(ids.graphics);
        const created = stats(true);
        for (const name of ["processor", "memory", "temperature"])
            tryCompare(created[name], "available", true, 5000, name);
        compare(created.graphics.available, false);
        compare(created.graphics.reason, "This machine has no such sensor.");
        compare(daemon.subscribed.indexOf(ids.graphics), -1);
        // A value for a quantity that has no sensor is no sample either.
        daemon.sendRaw([ids.graphics], [50]);
        daemon.send(ids.processor, 25);
        tryCompare(created.processor, "value", 0.25);
        compare(created.graphics.series.length, 0);
        unwatch(created);
    }

    function test_an_absent_daemon_leaves_every_quantity_unavailable_with_a_sentence() {
        daemon.running = false;
        const created = stats(true);
        for (const name of quantityNames)
            tryCompare(created[name], "reason", absentReason, 5000, name);
        for (const name of quantityNames)
            compare(created[name].available, false, name);
        compare(created.processor.series.length, 0);
    }

    function test_a_daemon_that_comes_later_makes_the_quantities_available_without_a_new_look() {
        daemon.running = false;
        const created = stats(true);
        tryCompare(created.processor, "reason", absentReason);
        daemon.running = true;
        for (const name of quantityNames) {
            tryCompare(created[name], "available", true, 5000, name);
            compare(created[name].reason, "", name);
        }
        daemon.send(ids.processor, 50);
        tryCompare(created.processor, "value", 0.5);
        unwatch(created);
    }

    function test_a_daemon_that_leaves_and_returns_during_a_look_is_asked_again() {
        const created = watch();
        daemon.running = false;
        for (const name of quantityNames)
            tryCompare(created[name], "available", false, 5000, name);
        compare(created.processor.reason, absentReason);
        daemon.running = true;
        for (const name of quantityNames)
            tryCompare(created[name], "available", true, 5000, name);
        tryCompare(daemon, "clients", 1);
        daemon.send(ids.memory, 30);
        tryCompare(created.memory, "value", 0.3);
        unwatch(created);
    }

    function test_a_daemon_that_refuses_the_subscription_leaves_the_quantities_unavailable_with_a_sentence() {
        daemon.refusing = true;
        const created = stats(true);
        for (const name of quantityNames)
            tryCompare(created[name], "reason", "ksystemstats did not take the subscription.", 5000, name);
        compare(created.processor.available, false);
    }

    function test_values_that_are_no_finite_number_are_no_sample_data() {
        return [
            {
                tag: "text",
                value: "12"
            },
            {
                tag: "flag",
                value: true
            },
            {
                tag: "list",
                value: [1, 2]
            },
            {
                tag: "map",
                value: {
                    a: 1
                }
            },
            {
                tag: "not a number",
                value: NaN
            },
            {
                tag: "infinity",
                value: Infinity
            }
        ];
    }

    function test_values_that_are_no_finite_number_are_no_sample(data) {
        const created = watch();
        daemon.sendRaw([ids.processor], [data.value]);
        // Frames arrive in order: once this one is in, the one before it was handled.
        daemon.send(ids.processor, 50);
        tryCompare(created.processor, "value", 0.5);
        compare(created.processor.series.length, 1, "only the number is a sample");
        unwatch(created);
    }

    function test_a_value_for_a_sensor_nobody_asked_for_is_no_sample() {
        const created = watch();
        daemon.sendRaw(["disk/all/usage", ids.processor], [70, 20]);
        tryCompare(created.processor, "value", 0.2);
        compare(created.processor.series.length, 1);
        unwatch(created);
    }

    function test_a_frame_is_read_up_to_16_entries() {
        const created = watch();
        const filler = Array(15).fill("disk/all/usage");
        daemon.sendRaw(filler.concat([ids.processor]), Array(15).fill(1).concat([40]));
        tryCompare(created.processor, "value", 0.4);
        daemon.sendRaw(filler.concat(["disk/all/usage", ids.memory]), Array(16).fill(1).concat([90]));
        daemon.send(ids.graphics, 20);
        tryCompare(created.graphics, "value", 0.2);
        compare(created.memory.series.length, 0, "the 17th entry is not read");
        unwatch(created);
    }

    function test_a_look_that_ends_before_the_daemon_answered_leaves_no_client() {
        const created = stats(true);
        created.watching = false;
        tryCompare(daemon, "clients", 0);
        compare(daemon.subscribed.length, 0);
    }
}
