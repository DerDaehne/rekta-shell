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
    // The run without libksysguard's module on the import path has none of the sensors to talk to.
    readonly property bool hasSensorModule: {
        try {
            Qt.createQmlObject("import QtQml; import org.kde.ksysguard.sensors; QtObject {}", testCase);
            return true;
        } catch (error) {
            return false;
        }
    }

    // ksystemstats as a stand-in on the private bus, started by the test that needs it: the sensor module asks a daemon
    // again only when its sensors are made again, and re-subscribes to a restarted one for good, so one daemon serves every test.
    FakeSystemStats {
        id: daemon

        running: false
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

    function samplesOf(quantity) {
        return quantity.series.length;
    }

    // Watches until the daemon has answered every sensor's first read, so the next value it sends is a sample.
    function watch() {
        daemon.running = true;
        daemon.forget();
        const created = stats(true);
        for (const name of quantityNames) {
            tryCompare(created[name], "available", true);
            tryVerify(() => daemon.dataCalls(ids[name]) === 1);
        }
        return created;
    }

    function unwatch(created) {
        created.watching = false;
        tryVerify(() => daemon.subscribed.length === 0);
    }

    function init() {
        daemon.addSensor("cpu/all/usage", "Total Usage", 1002, 0, 100);
        daemon.addSensor("memory/physical/usedPercent", "Used Physical Memory Percentage", 1002, 0, 100);
        daemon.addSensor("gpu/gpu0/usage", "Graphics Usage", 1002, 0, 100);
        daemon.addSensor("cpu/all/averageTemperature", "Average CPU Temperature", 1000, 0, 0);
        daemon.forget();
    }

    function test_an_absent_daemon_leaves_every_quantity_unavailable_with_a_sentence_and_a_later_one_makes_them_available_at_the_next_look() {
        skipWithoutModule();
        daemon.running = false;
        const created = stats(true);
        // Nothing marks that a call went unanswered; the bus answers a missing name within milliseconds.
        wait(300);
        for (const name of quantityNames) {
            compare(created[name].available, false, name);
            verify(created[name].reason.endsWith("."), `${name}: ${created[name].reason}`);
        }
        compare(created.processor.series.length, 0);
        created.watching = false;
        daemon.running = true;
        created.watching = true;
        for (const name of quantityNames) {
            tryCompare(created[name], "available", true, 5000, name);
            compare(created[name].reason, "", name);
        }
        unwatch(created);
    }

    function test_the_service_holds_no_subscription_until_it_watches() {
        skipWithoutModule();
        daemon.running = true;
        const created = stats(false);
        watchAndStop(created);
        for (const name of quantityNames) {
            compare(daemon.subscribeCalls(ids[name]), 1, `${name} subscribed once, only when watched`);
            compare(daemon.unsubscribeCalls(ids[name]), 1, `${name} unsubscribed once, when no longer watched`);
        }
    }

    function watchAndStop(created) {
        created.watching = true;
        tryVerify(() => daemon.subscribed.length === quantityNames.length);
        compare(daemon.subscribed.slice().sort(), Object.values(ids).sort());
        unwatch(created);
    }

    function test_a_second_look_subscribes_again_and_a_pause_leaves_nothing_subscribed() {
        skipWithoutModule();
        const created = watch();
        unwatch(created);
        created.watching = true;
        tryVerify(() => daemon.subscribed.length === quantityNames.length);
        unwatch(created);
        compare(daemon.subscribeCalls(ids.processor), 2);
        compare(daemon.unsubscribeCalls(ids.processor), 2);
    }

    function test_a_new_look_starts_unknown_even_when_the_last_one_found_the_daemon() {
        skipWithoutModule();
        const created = watch();
        unwatch(created);
        compare(created.processor.available, true, "after the look the last state stands");
        created.watching = true;
        compare(created.processor.available, false);
        tryCompare(created.processor, "available", true);
        unwatch(created);
    }

    function test_the_answer_to_the_first_read_is_no_sample() {
        skipWithoutModule();
        const created = watch();
        compare(created.processor.series.length, 0);
        compare(created.processor.value, 0);
        unwatch(created);
    }

    function test_the_quantities_are_shares_from_0_to_1_and_the_temperature_is_degrees() {
        skipWithoutModule();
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
        skipWithoutModule();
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
        skipWithoutModule();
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

    function test_a_quantity_the_machine_lacks_is_unavailable_alone() {
        skipWithoutModule();
        daemon.removeSensor(ids.graphics);
        daemon.running = true;
        const created = stats(true);
        for (const name of ["processor", "memory", "temperature"])
            tryCompare(created[name], "available", true, 5000, name);
        compare(created.graphics.available, false);
        verify(created.graphics.reason.length > 0);
        daemon.send(ids.processor, 25);
        tryCompare(created.processor, "value", 0.25);
        unwatch(created);
    }

    function test_without_the_sensor_module_every_quantity_is_unavailable_with_its_reason_and_nothing_breaks() {
        if (hasSensorModule)
            skip("only the run without libksysguard's module misses it");
        const created = stats(true);
        tryCompare(created, "moduleMissing", true);
        for (const name of quantityNames) {
            compare(created[name].available, false, name);
            verify(created[name].reason.includes("not installed"), `${name}: ${created[name].reason}`);
        }
        created.watching = false;
        created.watching = true;
        compare(created.moduleMissing, true);
    }

    function skipWithoutModule() {
        if (!hasSensorModule)
            skip("this run goes without libksysguard's module");
    }
}
