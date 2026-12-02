pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import DBusCounterpart
import RektaShell.Apps
import Start

// The installed apps as Apps reads them from AppEntries' records: the list and the settings pages, what a read that finds
// every entry alike leaves unchanged, and the icons it looks up. Most tests hand each read records shaped as AppEntries
// makes them; AppEntries itself reads an empty directory meanwhile, so it changes nothing on its own.
// Lint reads Quickshell's own types, which lack what the stand-ins add for the test.
// qmllint disable missing-property
TestCase {
    id: testCase

    name: "Apps"

    // What the launcher was asked to start: [entry] for an app, [entry, action] for a desktop action.
    property var launched: []
    property var apps
    property var konsole
    property var dolphin
    property var firefox
    property var kate
    property var notes
    property var tweaks
    property var display
    property var sound
    // What AppEntries would hold: the apps and the pages.
    property var entries: []
    property int genericNameReads: 0

    FileFixture {
        id: quiet
    }

    Component {
        id: fixtureComponent

        FileFixture {}
    }

    Component {
        id: appsComponent

        Apps {
            launcher: QtObject {
                function launch(entry: var) {
                    testCase.launched = [...testCase.launched, [entry]];
                }

                function launchAction(entry: var, action: var) {
                    testCase.launched = [...testCase.launched, [entry, action]];
                }
            }
            usage: QtObject {
                function count(id: string) {
                }
            }
        }
    }

    SignalSpy {
        id: listSpy

        signalName: "listChanged"
    }

    SignalSpy {
        id: settingsSpy

        signalName: "settingsChanged"
    }

    // A record as AppEntries makes one of a desktop file.
    function entry(id: string, name: string, icon: string, actions: var): var {
        return {
            id: id,
            revision: 1,
            path: `/usr/share/applications/${id}.desktop`,
            name: name,
            genericName: `${name} app`,
            icon: icon,
            keywords: [name.toLowerCase(), "tool"],
            command: [`/usr/bin/${name.toLowerCase()}`],
            workingDirectory: "",
            startupClass: "",
            noDisplay: false,
            onlyShowIn: null,
            notShowIn: null,
            dbusActivatable: false,
            implements: [],
            actions: actions
        };
    }

    // A record whose file now reads otherwise, under the new revision AppEntries gives it.
    function edit(record: var, fields: var) {
        Object.assign(record, fields);
        record.revision++;
    }

    // A copy of `record` that counts the reads of its generic name, which describing an entry reads.
    function counted(record: var, fields: var): var {
        const copy = Object.assign({}, record, fields);
        const genericName = copy.genericName;
        Object.defineProperty(copy, "genericName", {
            get: () => {
                testCase.genericNameReads++;
                return genericName;
            }
        });
        return copy;
    }

    function action(id: string, name: string): var {
        return {
            id: id,
            name: name,
            icon: "",
            command: ["run", `--${id}`]
        };
    }

    // Five apps KDE shows, one only GNOME shows, and two System Settings pages, which carry NoDisplay.
    function makeEntries() {
        konsole = entry("org.kde.konsole", "Konsole", "utilities-terminal", []);
        dolphin = entry("org.kde.dolphin", "Dolphin", "system-file-manager", [action("home", "Persönlicher Ordner")]);
        firefox = entry("firefox", "Firefox", "firefox", [action("new-window", "New Window"), action("new-private-window", "New Private Window")]);
        kate = entry("org.kde.kate", "Kate", "kate", []);
        notes = entry("org.example.notes", "Notes", "notes", []);
        tweaks = Object.assign(entry("org.gnome.tweaks", "Tweaks", "tweaks", []), {
            onlyShowIn: ["GNOME"]
        });
        display = Object.assign(entry("kcm_kscreen", "Anzeige", "preferences-desktop-display", []), {
            noDisplay: true
        });
        sound = Object.assign(entry("kcm_pulseaudio", "Ton", "audio-volume-high", []), {
            noDisplay: true
        });
    }

    function install(shown: var) {
        entries = [...shown, display, sound];
    }

    function lookups(name: string): int {
        return Quickshell.lookedUp.filter(looked => looked === name).length;
    }

    // AppEntries reads a directory with nothing in it, once and for all.
    function initTestCase() {
        const scans = AppEntries.scans;
        AppEntries.dirs = [quiet.path("apps")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000);
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        launched = [];
        genericNameReads = 0;
        makeEntries();
        install([konsole, dolphin, firefox, kate, notes, tweaks]);
        Quickshell.themeIcons = ["utilities-terminal", "system-file-manager", "firefox", "kate", "preferences-desktop-display"];
        Quickshell.lookedUp = [];
        apps = createTemporaryObject(appsComponent, testCase);
        listSpy.target = apps;
        settingsSpy.target = apps;
        listSpy.clear();
        settingsSpy.clear();
    }

    function cleanup() {
        Quickshell.themeIcons = [];
    }

    function test_a_read_lists_the_apps_this_desktop_shows_a_to_z_and_the_settings_pages_as_described() {
        apps.read(entries);
        compare(apps.list.map(app => [app.id, app.name, app.genericName, app.exec, app.icon]), [["org.kde.dolphin", "Dolphin", "Dolphin app", "dolphin", "image://icon/system-file-manager"], ["firefox", "Firefox", "Firefox app", "firefox", "image://icon/firefox"], ["org.kde.kate", "Kate", "Kate app", "kate", "image://icon/kate"], ["org.kde.konsole", "Konsole", "Konsole app", "konsole", "image://icon/utilities-terminal"], ["org.example.notes", "Notes", "Notes app", "notes", ""]]);
        compare(apps.list[1].keywords, ["firefox", "tool"]);
        compare(apps.list[1].actions.map(desktopAction => [desktopAction.id, desktopAction.text]), [["desktop/firefox/new-window", "New Window"], ["desktop/firefox/new-private-window", "New Private Window"]]);
        compare(apps.settings.map(page => [page.id, page.name, page.exec, page.icon]), [["kcm_kscreen", "Anzeige", "", "image://icon/preferences-desktop-display"], ["kcm_pulseaudio", "Ton", "", ""]]);
        compare(listSpy.count, 1);
        compare(settingsSpy.count, 1);
    }

    function test_an_item_carries_the_words_the_search_finds_it_by_and_a_changed_entry_its_new_ones() {
        apps.read(entries);
        compare(apps.list.find(app => app.id === "org.kde.kate").wordLine, " kate kate app kate tool kate");
        edit(kate, { keywords: ["kate", "tool", "editor"] });
        apps.read(entries);
        compare(apps.list.find(app => app.id === "org.kde.kate").wordLine, " kate kate app kate tool editor kate");
    }

    function test_a_read_that_finds_every_entry_alike_changes_neither_list() {
        apps.read(entries);
        const list = apps.list;
        const settings = apps.settings;
        apps.read(entries);
        apps.read(entries.map(record => Object.assign({}, record)));
        verify(apps.list === list, "the same list");
        verify(apps.settings === settings, "the same pages");
        compare(listSpy.count, 1);
        compare(settingsSpy.count, 1);
    }

    function test_an_entry_that_changed_takes_its_place_a_to_z_and_one_this_desktop_no_longer_shows_leaves() {
        apps.read(entries);
        const before = apps.list;
        edit(kate, { name: "Zeta" });
        edit(tweaks, { onlyShowIn: null });
        edit(notes, { noDisplay: true });
        apps.read(entries);
        compare(apps.list.map(app => app.name), ["Dolphin", "Firefox", "Konsole", "Tweaks", "Zeta"]);
        verify([before[0], before[1], before[3]].every(app => apps.list.includes(app)), "the others' own items");
        edit(sound, { name: "Akustik" });
        apps.read(entries);
        compare(apps.settings.map(page => page.name), ["Akustik", "Anzeige"], "a page alike");
        edit(display, { onlyShowIn: ["GNOME"] });
        apps.read(entries);
        compare(apps.settings.map(page => page.name), ["Akustik"], "a page this desktop no longer shows");
    }

    function test_an_entry_that_changed_gets_a_new_item_and_every_other_app_keeps_its_own() {
        apps.read(entries);
        const before = apps.list;
        edit(kate, { name: "Kate Editor" });
        apps.read(entries);
        compare(listSpy.count, 2);
        compare(apps.list.map(app => app.name), ["Dolphin", "Firefox", "Kate Editor", "Konsole", "Notes"]);
        verify(apps.list[2] !== before[2], "a new item for Kate");
        verify([0, 1, 3, 4].every(k => apps.list[k] === before[k]), "the others' own items");
        compare(settingsSpy.count, 1);
    }

    function test_an_entry_whose_one_field_changed_gets_a_new_item_with_it_data() {
        return [
            {
                tag: "a desktop action more",
                id: "firefox",
                change: () => edit(firefox, { actions: [...firefox.actions, action("profile-manager", "Profile Manager")] }),
                shown: item => item.actions.map(desktopAction => desktopAction.text),
                expected: ["New Window", "New Private Window", "Profile Manager"]
            },
            {
                tag: "keywords",
                id: "org.kde.kate",
                change: () => edit(kate, { keywords: ["kate", "tool", "editor"] }),
                shown: item => item.keywords,
                expected: ["kate", "tool", "editor"]
            },
            {
                tag: "generic name",
                id: "org.kde.kate",
                change: () => edit(kate, { genericName: "Text Editor" }),
                shown: item => item.genericName,
                expected: "Text Editor"
            },
            {
                tag: "the interfaces it implements",
                id: "org.kde.kate",
                change: () => edit(kate, { implements: ["rekta.Actions1"] }),
                shown: item => item.implements,
                expected: ["rekta.Actions1"]
            },
            {
                tag: "program",
                id: "org.kde.kate",
                change: () => edit(kate, { command: ["/usr/bin/kwrite"] }),
                shown: item => item.exec,
                expected: "kwrite"
            }
        ];
    }

    function test_an_entry_whose_one_field_changed_gets_a_new_item_with_it(data) {
        apps.read(entries);
        const before = apps.list.find(app => app.id === data.id);
        data.change();
        apps.read(entries);
        compare(listSpy.count, 2);
        const item = apps.list.find(app => app.id === data.id);
        verify(item !== before, "a new item");
        compare(data.shown(item), data.expected);
    }

    function test_an_app_installed_then_removed_changes_the_list_each_time_and_the_others_keep_their_items() {
        apps.read(entries);
        const before = apps.list;
        const elisa = entry("org.kde.elisa", "Elisa", "elisa", []);
        install([konsole, dolphin, firefox, kate, notes, tweaks, elisa]);
        apps.read(entries);
        compare(apps.list.map(app => app.name), ["Dolphin", "Elisa", "Firefox", "Kate", "Konsole", "Notes"]);
        verify(before.every(app => apps.list.includes(app)), "the others' own items");
        install([konsole, dolphin, firefox, kate, notes, tweaks]);
        apps.read(entries);
        compare(apps.list.map(app => app.name), ["Dolphin", "Firefox", "Kate", "Konsole", "Notes"]);
        verify(apps.list.every((app, k) => app === before[k]), "the items from before");
        compare(listSpy.count, 3);
    }

    // AppEntries hands new records on every change; one of the same revision reads as the last one did.
    function test_an_entry_of_the_same_revision_keeps_its_item_undescribed_and_one_of_a_new_revision_is_described_anew() {
        apps.read(entries);
        const item = apps.list.find(app => app.id === "firefox");
        install([konsole, dolphin, counted(firefox, {}), kate, notes, tweaks]);
        apps.read(entries);
        compare(genericNameReads, 0, "not described again");
        verify(apps.list.find(app => app.id === "firefox") === item, "the same item");
        compare(listSpy.count, 1);
        item.launch();
        item.actions[1].run();
        compare(launched.map(call => call.map(part => part.id)), [["firefox"], ["firefox", "new-private-window"]]);
        install([konsole, dolphin, counted(firefox, { revision: firefox.revision + 1 }), kate, notes, tweaks]);
        apps.read(entries);
        verify(genericNameReads > 0, "described anew");
        verify(apps.list.find(app => app.id === "firefox") !== item, "a new item");
    }

    function test_an_icon_is_looked_up_once_found_or_missing_also_when_its_app_was_kept_and_is_then_described_anew() {
        apps.read(entries);
        apps.read(entries);
        edit(kate, { name: "Kate Editor" });
        apps.read(entries);
        edit(konsole, { name: "Konsole Terminal" });
        edit(sound, { name: "Klang" });
        apps.read(entries);
        compare(lookups("kate"), 1);
        compare(lookups("utilities-terminal"), 1, "found");
        compare(lookups("preferences-desktop-display"), 1);
        compare(lookups("notes"), 1);
        compare(lookups("audio-volume-high"), 1, "missing");
    }

    function test_an_icon_the_theme_gains_shows_once_its_app_is_listed_anew() {
        apps.read(entries);
        Quickshell.themeIcons = [...Quickshell.themeIcons, "notes"];
        apps.read(entries);
        compare(apps.list.find(app => app.id === "org.example.notes").icon, "");
        install([konsole, dolphin, firefox, kate, tweaks]);
        apps.read(entries);
        install([konsole, dolphin, firefox, kate, notes, tweaks]);
        apps.read(entries);
        compare(apps.list.find(app => app.id === "org.example.notes").icon, "image://icon/notes");
        compare(lookups("notes"), 2);
    }

    function test_an_icon_no_entry_names_any_more_is_looked_up_anew_when_an_app_names_it_again() {
        apps.read(entries);
        install([konsole, dolphin, firefox, notes, tweaks]);
        Quickshell.themeIcons = Quickshell.themeIcons.filter(name => name !== "kate");
        apps.read(entries);
        install([konsole, dolphin, firefox, kate, notes, tweaks]);
        apps.read(entries);
        compare(apps.list.find(app => app.id === "org.kde.kate").icon, "");
        compare(lookups("kate"), 2);
    }

    function test_apps_reads_what_app_entries_reads_at_once_and_again_as_it_changes() {
        const files = createTemporaryObject(fixtureComponent, testCase);
        files.write("apps/org.example.Wired.desktop", "[Desktop Entry]\nType=Application\nName=Wired\nExec=wired --now %U\n");
        files.write("apps/kcm_wired.desktop", "[Desktop Entry]\nType=Application\nName=Verdrahtet\nNoDisplay=true\n");
        AppEntries.dirs = [files.path("apps")];
        tryVerify(() => apps.list?.length === 1, 5000);
        compare([apps.list[0].id, apps.list[0].exec], ["org.example.Wired", "wired"]);
        compare(apps.settings.map(page => page.id), ["kcm_wired"]);
        const another = createTemporaryObject(appsComponent, testCase);
        compare(another.list.map(app => app.id), ["org.example.Wired"], "an Apps made later reads at once");
        files.write("apps/org.example.Late.desktop", "[Desktop Entry]\nType=Application\nName=Late\n");
        tryVerify(() => apps.list.length === 2, 5000);
        compare(another.list.map(app => app.id), ["org.example.Late", "org.example.Wired"]);
        AppEntries.dirs = [quiet.path("apps")];
        tryVerify(() => apps.list.length === 0, 5000);
    }

    // AppEntries lists its entries by desktop file ID, so a new entry with an earlier ID moves every later one up a place.
    function test_an_app_kept_across_reads_starts_its_own_entry_after_an_entry_with_an_earlier_id_arrives() {
        const files = createTemporaryObject(fixtureComponent, testCase);
        // As an AppImage writes them, with keywords, an interface and an action more, so each held field can be told apart.
        files.write("apps/sharkord.desktop", "[Desktop Entry]\nType=Application\nName=Sharkord\nComment=Sharkord desktop app\nExec=env DESKTOPINTEGRATION=1 /opt/sharkord/sharkord.AppImage --no-sandbox %U\nTryExec=/opt/sharkord/sharkord.AppImage\nIcon=/opt/sharkord/sharkord.png\nStartupWMClass=com.sharkord.Sharkord\nX-AppImage-Version=0.1.0\nMimeType=x-scheme-handler/sharkord;\nCategories=Network;\nKeywords=chat;voice;\nImplements=rekta.Actions1;\nActions=new-server;\n\n[Desktop Action new-server]\nName=New Server\nExec=env DESKTOPINTEGRATION=1 /opt/sharkord/sharkord.AppImage --new-server\n");
        files.write("apps/com.sharkord.Sharkord.desktop", "[Desktop Entry]\nType=Application\nName=Sharkord\nExec=\"/opt/sharkord/sharkord.AppImage\" %u\nIcon=com.sharkord.Sharkord\nNoDisplay=true\nMimeType=x-scheme-handler/sharkord;\nX-Sharkord-Generated=true\n");
        files.write("apps/rekta-settings.desktop", "[Desktop Entry]\nType=Application\nName=rekta einstellungen\nGenericName=Settings\nExec=rekta-settings\n");
        AppEntries.dirs = [files.path("apps")];
        try {
            tryVerify(() => apps.list?.length === 2, 5000);
            const sharkord = apps.list.find(app => app.id === "sharkord");
            files.write("apps/chrome-example-Default.desktop", "[Desktop Entry]\nType=Application\nName=Sharkord Server\nExec=browser --app-id=example\n");
            tryVerify(() => apps.list.length === 3, 5000);
            verify(apps.list.includes(sharkord), "the item was kept, not described anew");
            sharkord.launch();
            sharkord.actions[0].run();
            compare(launched.map(call => call.map(part => part.id)), [["sharkord"], ["sharkord", "new-server"]]);
            compare(launched[0][0].command, ["env", "DESKTOPINTEGRATION=1", "/opt/sharkord/sharkord.AppImage", "--no-sandbox"]);
            compare(launched[1][1].command, ["env", "DESKTOPINTEGRATION=1", "/opt/sharkord/sharkord.AppImage", "--new-server"]);
            compare(sharkord.implements, ["rekta.Actions1"]);
            compare(sharkord.keywords, ["chat", "voice"]);
        } finally {
            AppEntries.dirs = [quiet.path("apps")];
        }
        tryVerify(() => apps.list.length === 0, 5000);
    }
}
