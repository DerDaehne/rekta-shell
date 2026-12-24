pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import RektaShell.DBus
import Rekta
import Settings
import "../shell/services"

TestCase {
    id: testCase

    name: "Tiling"

    readonly property var wide: ({ name: "WIDE", width: 1920, height: 1080 })
    readonly property var tall: ({ name: "TALL", width: 1080, height: 1920 })

    // The members KWin was called with, in order.
    property var asked: []
    property bool tiles: true
    property bool installed: true
    property var services: []
    // Runs when KWin is told to read its configuration.
    property var onReconfigure: () => {}

    Counterpart {
        id: bus
    }

    Component {
        id: kwinComponent

        DBusConnection {
            handler: (path, interfaceName, member, args) => {
                testCase.asked.push(member);
                if (member === "reconfigure")
                    testCase.onReconfigure();
                return member === "isScriptLoaded" ? testCase.tiles && args[0] === "krohnkite" : undefined;
            }
        }
    }

    Component {
        id: layersComponent

        Layers {
            writableKeys: ["tilingWide", "tilingTall"]
            onWriteRequested: text => userText = text
        }
    }

    Component {
        id: fileComponent

        QtObject {
            property string content: ""
            property int writes: 0
            property int msToWrite: 0
            property bool locked: false
            property bool writeFailed: false

            function text(): string {
                return content;
            }

            function setText(text: string) {
                if (locked) {
                    writeFailed = true;
                    return;
                }
                if (msToWrite > 0)
                    testCase.wait(msToWrite);
                content = text;
                writes++;
            }
        }
    }

    Component {
        id: tilingComponent

        Tiling {
            sessionDesktop: "rekta"
            windows: ({ active: null })
            primaryScreen: testCase.wide
            isInstalled: () => testCase.installed
        }
    }

    SignalSpy {
        id: answers

        signalName: "told"
    }

    SignalSpy {
        id: refusals

        signalName: "refused"
    }

    function init() {
        asked = [];
        tiles = true;
        installed = true;
        onReconfigure = () => {};
        failOnWarning(/TypeError|ReferenceError/);
        tryVerify(() => bus.nameOwner("org.kde.KWin") === "");
        const kwin = createTemporaryObject(kwinComponent, testCase);
        verify(kwin.own("org.kde.KWin", "/KWin", '<interface name="org.kde.KWin"><method name="reconfigure"/></interface>'));
        verify(kwin.own("org.kde.KWin", "/Scripting", '<interface name="org.kde.kwin.Scripting"><method name="isScriptLoaded"><arg type="s" direction="in"/><arg type="b" direction="out"/></method></interface>'));
    }

    // Before the settings and files the test made for them go.
    function cleanup() {
        services.forEach(service => service.destroy());
        services = [];
        wait(0);
    }

    function tiling(properties: var, user: var): var {
        const service = tilingComponent.createObject(testCase, Object.assign({
            settings: createTemporaryObject(layersComponent, testCase, { userText: JSON.stringify(user ?? {}) }),
            file: createTemporaryObject(fileComponent, testCase),
            screens: [wide, tall]
        }, properties));
        verify(service);
        services.push(service);
        return service;
    }

    // Longer than the screens take to settle, and every call to KWin made before has been answered.
    function settle(service: var) {
        wait(service.settling.interval + 50);
        let back = false;
        service.kwin.call("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", ["other"], "s", () => back = true);
        tryVerify(() => back);
    }

    function reconfigured(): int {
        return asked.filter(member => member === "reconfigure").length;
    }

    function on(screen: var): var {
        return { active: { isOn: other => other.name === screen.name } };
    }

    function test_the_first_start_writes_once_and_tells_kwin_once() {
        const service = tiling();
        settle(service);
        compare(service.file.writes, 1);
        compare(service.file.content, service.wanted);
        compare(reconfigured(), 1);
    }

    function test_a_start_with_nothing_changed_writes_nothing_and_leaves_kwin_alone() {
        const first = tiling();
        settle(first);
        asked = [];
        const again = tiling({ file: first.file });
        settle(again);
        compare(first.file.writes, 1);
        compare(reconfigured(), 0);
    }

    function test_a_choice_changed_in_the_settings_is_written_at_once() {
        const service = tiling();
        settle(service);
        service.settings.userText = '{"tilingGap":"narrow"}';
        tryCompare(service.file, "writes", 2, service.settling.interval / 2);
        verify(service.file.content.includes(`screenGapBetween[$i]=${Tokens.spaceS}\n`));
        settle(service);
        compare(service.file.writes, 2);
        compare(reconfigured(), 2);
    }

    function test_another_setting_changed_writes_nothing() {
        const service = tiling();
        settle(service);
        service.settings.userText = '{"density":"compact"}';
        settle(service);
        compare(service.file.writes, 1);
    }

    function test_several_changes_of_the_screens_make_one_file_and_a_screen_that_goes_makes_none() {
        const service = tiling({ screens: [wide] });
        settle(service);
        service.screens = [{ name: "WIDE", width: 1080, height: 1080 }];
        service.screens = [{ name: "WIDE", width: 1080, height: 1920 }];
        wait(service.settling.interval / 4);
        service.screens = [{ name: "WIDE", width: 1080, height: 1920 }, tall];
        settle(service);
        compare(service.file.writes, 2);
        verify(service.file.content.includes("=WIDE:stacked,TALL:stacked,:tile\n"));
        service.screens = [tall];
        settle(service);
        service.screens = [];
        settle(service);
        compare(service.file.writes, 2);
        compare(reconfigured(), 2);
    }

    function test_a_screen_that_comes_back_in_another_format_gets_the_arrangement_of_that_format() {
        const service = tiling();
        settle(service);
        service.screens = [wide];
        settle(service);
        compare(service.file.writes, 1);
        service.screens = [wide, { name: "TALL", width: 1920, height: 1080 }];
        settle(service);
        compare(service.file.writes, 2);
        verify(service.file.content.includes("screenDefaultLayout=:tile\n"));
        compare(reconfigured(), 2);
    }

    function test_a_broken_settings_file_keeps_the_last_choice_until_it_is_mended() {
        ignoreWarning(/settings.json holds no JSON object/);
        const service = tiling({}, { tiling: "off" });
        settle(service);
        service.settings.userText = '{"tiling":"off",';
        settle(service);
        compare(service.file.writes, 1);
        compare(reconfigured(), 1);
        verify(service.file.content.includes("krohnkiteEnabled[$i]=false\n"));
        service.settings.userText = '{"tiling":"on"}';
        settle(service);
        compare(service.file.writes, 2);
        verify(service.file.content.includes("krohnkiteEnabled[$i]=true\n"));
    }

    function test_kwin_is_told_to_read_the_file_only_once_it_is_written() {
        const service = tiling();
        service.file.msToWrite = 50;
        let read = "";
        onReconfigure = () => read = service.file.content;
        settle(service);
        settle(service);
        verify(read !== "");
        compare(read, service.wanted);
    }

    function test_outside_the_rekta_session_nothing_is_written() {
        const service = tiling({ sessionDesktop: "KDE" });
        settle(service);
        compare(service.file.writes, 0);
        compare(reconfigured(), 0);
    }

    function test_the_shortcut_changes_the_format_of_the_active_windows_screen_alone_and_back_data() {
        return [
            { tag: "wide", screen: wide, key: "tilingWide", other: "columns", first: "left" },
            { tag: "tall", screen: tall, key: "tilingTall", other: "halves", first: "top" }
        ];
    }

    function test_the_shortcut_changes_the_format_of_the_active_windows_screen_alone_and_back(data) {
        const service = tiling({ windows: on(data.screen) });
        settle(service);
        service.switchArrangement();
        tryCompare(service.file, "writes", 2, service.settling.interval / 2, "a press does not wait for the screens to settle");
        settle(service);
        compare(JSON.parse(service.settings.userText), { version: 1, [data.key]: data.other });
        compare(service.file.writes, 2);
        service.switchArrangement();
        settle(service);
        compare(JSON.parse(service.settings.userText), { version: 1, [data.key]: data.first });
        compare(service.file.writes, 3);
        verify(service.file.content.includes("screenDefaultLayout[$i]=TALL:stacked,:tile\n"));
    }

    function test_the_shortcut_changes_nothing_while_windows_float_or_do_not_tile_and_says_why_data() {
        return [
            { tag: "free", user: { tilingWide: "free" }, tiles: true, installed: true, says: "fenster kacheln hier nicht" },
            { tag: "tiling off", user: {}, tiles: false, installed: true, says: "kacheln ist aus" },
            { tag: "not installed", user: {}, tiles: false, installed: false, says: "kacheln ist nicht installiert" }
        ];
    }

    function test_the_shortcut_changes_nothing_while_windows_float_or_do_not_tile_and_says_why(data) {
        tiles = data.tiles;
        installed = data.installed;
        const service = tiling({ windows: on(wide) }, data.user);
        settle(service);
        const before = service.settings.userText;
        listenTo(service);
        service.switchArrangement();
        settle(service);
        compare(service.settings.userText, before);
        compare(service.file.writes, 1);
        compare(answered(), ["window", data.says, "WIDE"]);
    }

    function test_the_shortcut_names_the_new_arrangement_and_its_screen_before_kwin_reads_the_file_data() {
        return [
            { tag: "wide", windows: on(wide), said: ["arrangement-columns", "alle nebeneinander", "WIDE"], back: ["arrangement-left", "eins groß links", "WIDE"] },
            { tag: "tall", windows: on(tall), said: ["arrangement-halves", "immer halbieren", "TALL"], back: ["arrangement-top", "eins groß oben", "TALL"] },
            { tag: "no active window, so the primary screen", windows: { active: null }, said: ["arrangement-columns", "alle nebeneinander", "WIDE"], back: ["arrangement-left", "eins groß links", "WIDE"] }
        ];
    }

    function test_the_shortcut_names_the_new_arrangement_and_its_screen_before_kwin_reads_the_file(data) {
        const service = tiling({ windows: data.windows });
        settle(service);
        listenTo(service);
        let toldWhenRead = -1;
        onReconfigure = () => toldWhenRead = answers.count;
        service.switchArrangement();
        settle(service);
        compare(answered(), data.said);
        compare(toldWhenRead, 1);
        answers.clear();
        service.switchArrangement();
        settle(service);
        compare(answered(), data.back);
        verify(findIcon(data.said[0]) && findIcon(data.back[0]), "Icon draws both");
    }

    Component {
        id: iconComponent

        Icon {}
    }

    function findIcon(name: string): bool {
        return createTemporaryObject(iconComponent, testCase, { name }).paths !== null;
    }

    function listenTo(service: var) {
        answers.target = service;
        answers.clear();
    }

    // The one answer there was, its screen by name.
    function answered(): var {
        compare(answers.count, 1);
        const [icon, text, screen] = answers.signalArguments[0];
        return [icon, text, screen.name];
    }

    function test_a_settings_file_that_cannot_be_written_refuses_the_shortcut() {
        const service = tiling({ windows: on(wide) }, { version: 2 });
        refusals.target = service;
        refusals.clear();
        settle(service);
        listenTo(service);
        service.switchArrangement();
        settle(service);
        compare(refusals.signalArguments.map(args => args[0]), ["settings.json"]);
        compare(answers.count, 0, "it names no arrangement that does not hold");
    }

    function test_a_kwinrc_that_cannot_be_written_refuses_the_shortcut_and_the_settings_say_what_applies() {
        const service = tiling({ windows: on(wide) });
        refusals.target = service;
        refusals.clear();
        settle(service);
        listenTo(service);
        const before = service.file.content;
        const calls = reconfigured();
        service.file.locked = true;
        service.switchArrangement();
        settle(service);
        compare(refusals.signalArguments.map(args => args[0]), ["kwinrc"]);
        compare(answers.count, 0, "it names no arrangement that does not apply");
        compare(service.settings.value("tilingWide"), "left");
        compare(service.file.content, before);
        compare(reconfigured(), calls, "KWin has nothing new to read");
        service.file.locked = false;
        service.switchArrangement();
        settle(service);
        compare(answered(), ["arrangement-columns", "alle nebeneinander", "WIDE"]);
        compare(refusals.count, 1);
    }

    function test_an_unknown_value_is_named_once_in_the_journal() {
        ignoreWarning("rekta-shell: settings: tilingTall is \"rows\", not one of top, halves, free; it counts as not set");
        failOnWarning(/counts as not set/);
        const service = tiling({}, { tilingTall: "rows" });
        settle(service);
        verify(service.file.content.includes("=TALL:stacked,"));
    }
}
