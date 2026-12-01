import QtQuick
import QtTest
import DBusCounterpart
import RektaShell.Apps

// AppEntries over directories a test writes: what it reads of a desktop file, as Quickshell 0.3 read it, which file
// wins under an ID, how it looks an entry up, which changes it reads again and which it leaves alone. A second run reads
// in German (LC_MESSAGES=de_DE.UTF-8@euro) for the translations.
TestCase {
    id: testCase

    name: "AppEntries"

    // AppEntries waits this long for a burst of changes to settle before it reads them.
    readonly property int settle: 100
    // Whether this run reads in German, as Qt's locale says.
    property bool german
    property var files

    Component {
        id: fixtureComponent

        FileFixture {}
    }

    SignalSpy {
        id: changes

        target: AppEntries
        signalName: "entriesChanged"
    }

    function desktopFile(lines: var): string {
        return ["[Desktop Entry]", ...lines, ""].join("\n");
    }

    function app(name: string, more: var): string {
        return desktopFile(["Type=Application", `Name=${name}`, ...(more ?? [])]);
    }

    // Points AppEntries at these directories of the fixture, first first, and waits until it has read them, put up its
    // watches and read once more, as it does after a new watch.
    function readFrom(dirs: var) {
        const scans = AppEntries.scans;
        AppEntries.dirs = dirs.map(dir => files.path(dir));
        tryVerify(() => AppEntries.scans >= scans + 2, 5000, "read twice");
        changes.clear();
    }

    function ids(): var {
        return AppEntries.entries.map(entry => entry.id);
    }

    // A change that brings one update of the entries, and none after it.
    function expectOneUpdate(change: var) {
        changes.clear();
        change();
        changes.wait(5000);
        wait(settle * 4);
        compare(changes.count, 1, "one update");
    }

    // A change no entry depends on: no read follows it.
    function expectNoRead(change: var, what: string) {
        const scans = AppEntries.scans;
        change();
        wait(settle * 4);
        compare(AppEntries.scans, scans, `no read after ${what}`);
    }

    // Takes AppEntries away from the fixture before it goes, so its removal is read by no test after this one.
    function letGo() {
        const scans = AppEntries.scans;
        AppEntries.dirs = [];
        tryVerify(() => AppEntries.scans >= scans + 1, 5000, "read nothing");
    }

    function initTestCase() {
        files = createTemporaryObject(fixtureComponent, testCase);
        files.write("probe/apps/probe.desktop", app("C", ["Name[de]=de"]));
        readFrom(["probe/apps"]);
        // Qt takes its language from LC_MESSAGES, else LANG, as AppEntries must (the runner passes no LC_ALL), so a run
        // that reads the wrong variable fails here instead of skipping the tests of the other language.
        german = Qt.locale().name.startsWith("de");
        compare(AppEntries.byId("probe").name, german ? "de" : "C", "the probe in the language LC_MESSAGES names");
        letGo();
    }

    function init() {
        files = createTemporaryObject(fixtureComponent, testCase);
    }

    function cleanup() {
        if (AppEntries.dirs.length > 0)
            letGo();
    }

    function test_an_application_s_entry_holds_the_keys_the_shell_reads() {
        files.write("apps/org.example.Full.desktop", app("Full", ["GenericName=Example App", "Icon=example-full", "Keywords=one;two;;three;", "StartupWMClass=FullClass", "Path=/srv/work", "Exec=full --start %U", "Implements=rekta.Actions1;org.example.Other;", "DBusActivatable=true", "OnlyShowIn=KDE;GNOME;", "NotShowIn=XFCE;"]));
        readFrom(["apps"]);
        const full = AppEntries.byId("org.example.Full");
        compare(typeof full.revision, "number");
        compare(full, {
            id: "org.example.Full",
            revision: full.revision,
            path: files.path("apps/org.example.Full.desktop"),
            name: "Full",
            genericName: "Example App",
            icon: "example-full",
            keywords: ["one", "two", "three"],
            command: ["full", "--start"],
            workingDirectory: "/srv/work",
            startupClass: "FullClass",
            noDisplay: false,
            onlyShowIn: ["KDE", "GNOME"],
            notShowIn: ["XFCE"],
            dbusActivatable: true,
            implements: ["rekta.Actions1", "org.example.Other"],
            actions: []
        });
    }

    function test_an_entry_without_a_show_in_key_has_null_there_and_an_empty_key_an_empty_list() {
        files.write("apps/plain.desktop", app("Plain"));
        files.write("apps/nowhere.desktop", app("Nowhere", ["OnlyShowIn=", "NotShowIn="]));
        readFrom(["apps"]);
        compare([AppEntries.byId("plain").onlyShowIn, AppEntries.byId("plain").notShowIn], [null, null]);
        compare([AppEntries.byId("nowhere").onlyShowIn, AppEntries.byId("nowhere").notShowIn], [[], []]);
    }

    function test_only_another_type_a_missing_name_or_hidden_makes_no_entry_and_no_display_stays_one() {
        files.write("apps/link.desktop", desktopFile(["Type=Link", "Name=Link", "URL=https://example.org"]));
        files.write("apps/untyped.desktop", desktopFile(["Name=Untyped"]));
        files.write("apps/nameless.desktop", desktopFile(["Type=Application", "Exec=nameless"]));
        files.write("apps/hidden.desktop", app("Hidden", ["Hidden=true"]));
        files.write("apps/page.desktop", app("Page", ["NoDisplay=true"]));
        files.write("apps/notes.txt", app("Not a desktop file"));
        readFrom(["apps"]);
        compare(ids(), ["page"]);
        verify(AppEntries.byId("page").noDisplay);
    }

    function test_a_flag_is_set_only_by_true_in_lower_case() {
        files.write("apps/yes.desktop", app("Yes", ["DBusActivatable=yes", "NoDisplay=1", "Hidden=yes"]));
        files.write("apps/capital.desktop", app("Capital", ["DBusActivatable=True", "NoDisplay=TRUE", "Hidden=True"]));
        files.write("apps/false.desktop", app("False", ["DBusActivatable=false", "NoDisplay=false", "Hidden=false"]));
        readFrom(["apps"]);
        compare(ids(), ["capital", "false", "yes"], "none hidden");
        for (const id of ["yes", "capital", "false"])
            compare([AppEntries.byId(id).dbusActivatable, AppEntries.byId(id).noDisplay], [false, false], id);
    }

    function test_desktop_actions_come_in_the_order_the_actions_key_lists_them_each_with_a_group_of_its_own() {
        files.write("apps/actions.desktop", app("Actions", ["Actions=second;first;missing;", "", "[Desktop Action first]", "Name=First", "Icon=first-icon", "Exec=actions --first", "", "[Desktop Action second]", "Name=Second", "Exec=actions --second %u", "", "[Desktop Action unlisted]", "Name=Unlisted", "Exec=actions --unlisted"]));
        readFrom(["apps"]);
        compare(AppEntries.byId("actions").actions, [
            {
                id: "second",
                name: "Second",
                icon: "",
                command: ["actions", "--second"]
            },
            {
                id: "first",
                name: "First",
                icon: "first-icon",
                command: ["actions", "--first"]
            }
        ]);
    }

    function test_exec_is_split_into_arguments_with_quoting_resolved_and_field_codes_dropped() {
        const cases = [
            [String.raw`app %U`, ["app"]],
            [String.raw`"/opt/My App/run" --flag %f`, ["/opt/My App/run", "--flag"]],
            [String.raw`app --title=%c 100%%`, ["app", "--title=", "100%"]],
            [String.raw`sh -c "echo \\"hi\\" \\$HOME"`, ["sh", "-c", `echo "hi" $HOME`]],
            [String.raw`tool "a\\\\b"`, ["tool", String.raw`a\b`]],
            [String.raw`tool 'one two' ""`, ["tool", "one two"]],
            [String.raw`sh -c 'echo "two words"'`, ["sh", "-c", `echo "two words"`]],
            [String.raw`say "it's here"`, ["say", "it's here"]]
        ];
        cases.forEach(([exec], k) => files.write(`apps/exec${k}.desktop`, app(`Exec ${k}`, [`Exec=${exec}`])));
        readFrom(["apps"]);
        cases.forEach(([exec, command], k) => compare(AppEntries.byId(`exec${k}`).command, command, exec));
    }

    function test_space_around_the_equals_sign_comments_and_keys_before_a_group_do_not_count() {
        files.write("apps/spaced.desktop", ["Name=Outside", "[Desktop Entry]", "# Name=Comment", "Type = Application", "Name = Spaced", "DBusActivatable =true", ""].join("\n"));
        readFrom(["apps"]);
        compare([AppEntries.byId("spaced").name, AppEntries.byId("spaced").dbusActivatable], ["Spaced", true]);
    }

    function test_the_value_in_the_language_read_is_taken_else_the_untranslated_one() {
        if (german)
            skip("the German run reads the translations");
        files.write("apps/before.desktop", app("Plain", ["Name[de]=Deutsch"]));
        files.write("apps/after.desktop", desktopFile(["Type=Application", "Name[de]=Deutsch", "Name=Plain"]));
        readFrom(["apps"]);
        compare([AppEntries.byId("before").name, AppEntries.byId("after").name], ["Plain", "Plain"]);
    }

    function test_the_translation_that_fits_the_locale_best_is_taken_whatever_the_order() {
        if (!german)
            skip("only the German run reads de_DE@euro");
        const cases = [
            [["Name=Plain", "Name[de]=Sprache"], "Sprache"],
            [["Name[de_DE]=Land", "Name[de]=Sprache"], "Land"],
            [["Name[de_DE.UTF-8]=Land", "Name=Plain"], "Land"],
            [["Name[de_DE@euro]=Voll", "Name[de_DE]=Land"], "Voll"],
            [["Name[de_DE]=Land", "Name[de@euro]=Zusatz"], "Land"],
            [["Name[de@euro]=Zusatz", "Name[de]=Sprache"], "Zusatz"],
            [["Name=Plain", "Name[de_AT]=Österreich", "Name[de@alt]=Alt", "Name[fr]=Français"], "Plain"],
            [["Name[fr]=Français", "Name=Plain"], "Plain"]
        ];
        cases.forEach(([lines], k) => files.write(`apps/locale${k}.desktop`, desktopFile(["Type=Application", ...lines])));
        files.write("apps/more.desktop", app("More", ["GenericName=Viewer", "GenericName[de]=Betrachter", "Keywords=picture;", "Keywords[de]=Bild;Foto;", "Actions=open;", "[Desktop Action open]", "Name=Open", "Name[de_DE]=Öffnen", "Exec=more"]));
        readFrom(["apps"]);
        cases.forEach(([lines, name], k) => compare(AppEntries.byId(`locale${k}`).name, name, lines.join(" ")));
        const more = AppEntries.byId("more");
        compare([more.genericName, more.keywords, more.actions[0].name], ["Betrachter", ["Bild", "Foto"], "Öffnen"]);
    }

    function test_a_subdirectory_s_files_take_its_name_and_a_dash_before_their_ids() {
        files.write("apps/kde/org.kde.konsole.desktop", app("Konsole"));
        files.write("apps/a/b/c.desktop", app("Deep"));
        readFrom(["apps"]);
        compare(ids(), ["a-b-c", "kde-org.kde.konsole"]);
        compare(AppEntries.byId("kde-org.kde.konsole").path, files.path("apps/kde/org.kde.konsole.desktop"));
    }

    function test_a_link_back_up_the_tree_is_read_once() {
        files.write("apps/one.desktop", app("One"));
        files.link(".", "apps/again");
        readFrom(["apps"]);
        compare(ids(), ["one"]);
    }

    function test_the_first_directory_s_file_wins_and_its_hidden_one_masks_the_others_but_a_nameless_one_does_not() {
        files.write("home/apps/both.desktop", app("Home"));
        files.write("system/apps/both.desktop", app("System"));
        files.write("home/apps/masked.desktop", app("Masked", ["Hidden=true"]));
        files.write("system/apps/masked.desktop", app("Masked"));
        files.write("home/apps/kept.desktop", desktopFile(["Type=Application"]));
        files.write("system/apps/kept.desktop", app("Kept"));
        files.write("home/apps/shown.desktop", app("Shown"));
        files.write("system/apps/shown.desktop", app("Shown", ["Hidden=true"]));
        readFrom(["home/apps", "system/apps"]);
        compare(ids(), ["both", "kept", "shown"]);
        compare(AppEntries.byId("both").name, "Home");
        compare(AppEntries.byId("kept").path, files.path("system/apps/kept.desktop"));
    }

    function test_a_directory_named_twice_or_by_a_relative_path_is_read_once_or_not_at_all() {
        files.write("apps/one.desktop", app("One"));
        files.write("other/two.desktop", app("Two"));
        const scans = AppEntries.scans;
        // The relative one names a real directory, read from / or from the working directory ("../" stops at /).
        AppEntries.dirs = [files.path("apps"), files.path("apps"), "../".repeat(64) + files.path("other").slice(1)];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000);
        compare(ids(), ["one"]);
    }

    function test_directories_set_anew_while_a_read_runs_never_show_the_entries_of_the_ones_before() {
        files.write("old/old.desktop", app("Old"));
        files.write("new/new.desktop", app("New"));
        const seen = [];
        const record = () => seen.push(ids());
        AppEntries.entriesChanged.connect(record);
        const scans = AppEntries.scans;
        AppEntries.dirs = [files.path("old")];
        AppEntries.dirs = [files.path("new")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000, "read twice");
        AppEntries.entriesChanged.disconnect(record);
        compare(seen, [["new"]]);
    }

    function test_directories_set_anew_from_the_scanned_signal_never_show_the_entries_of_the_ones_before() {
        files.write("old/old.desktop", app("Old"));
        files.write("new/new.desktop", app("New"));
        const seen = [];
        let switched = false;
        const switchOnce = () => {
            if (switched)
                return;
            switched = true;
            AppEntries.dirs = [files.path("new")];
        };
        const record = () => seen.push(ids());
        AppEntries.scanned.connect(switchOnce);
        AppEntries.entriesChanged.connect(record);
        const scans = AppEntries.scans;
        AppEntries.dirs = [files.path("old")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000, "read twice");
        AppEntries.scanned.disconnect(switchOnce);
        AppEntries.entriesChanged.disconnect(record);
        compare(seen, [["new"]]);
    }

    function test_a_handler_setting_the_directories_away_and_back_keeps_the_read() {
        files.write("old/old.desktop", app("Old"));
        files.write("new/new.desktop", app("New"));
        const seen = [];
        let switched = false;
        const awayAndBack = () => {
            if (switched)
                return;
            switched = true;
            AppEntries.dirs = [files.path("new")];
            AppEntries.dirs = [files.path("old")];
        };
        const scans = AppEntries.scans;
        const record = () => seen.push([AppEntries.scans - scans, ids(), AppEntries.ready]);
        AppEntries.scanned.connect(awayAndBack);
        AppEntries.entriesChanged.connect(record);
        AppEntries.dirs = [files.path("old")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000, "read twice");
        AppEntries.scanned.disconnect(awayAndBack);
        AppEntries.entriesChanged.disconnect(record);
        compare(seen, [[1, ["old"], true]]);
    }

    function revision(id: string): int {
        return AppEntries.byId(id).revision;
    }

    function test_an_entry_keeps_its_revision_while_its_file_reads_the_same_and_gets_a_new_one_once_it_reads_otherwise() {
        files.write("apps/kept.desktop", app("Kept"));
        files.write("apps/changed.desktop", app("Changed"));
        readFrom(["apps"]);
        const kept = revision("kept");
        const before = revision("changed");
        expectOneUpdate(() => files.write("apps/changed.desktop", app("Renamed")));
        compare(revision("kept"), kept, "a file left alone");
        verify(revision("changed") !== before, "a file that reads otherwise");
        const scans = AppEntries.scans;
        files.write("apps/kept.desktop", app("Kept"));
        tryVerify(() => AppEntries.scans === scans + 1, 5000, "read again");
        compare(revision("kept"), kept, "a file written again alike");
    }

    // The ID stays, but the file differs, and with it what the path tells of the app (its D-Bus name).
    function test_an_entry_that_another_file_takes_over_alike_gets_a_new_revision() {
        files.write("system/apps/same.desktop", app("Same"));
        files.makeDir("home/apps");
        readFrom(["home/apps", "system/apps"]);
        const before = revision("same");
        expectOneUpdate(() => files.write("home/apps/same.desktop", app("Same")));
        compare(AppEntries.byId("same").path, files.path("home/apps/same.desktop"));
        verify(revision("same") !== before);
    }

    function test_a_read_dropped_for_directories_set_anew_from_the_scanned_signal_gives_no_entry_a_new_revision() {
        files.write("apps/kept.desktop", app("Kept"));
        files.makeDir("more");
        readFrom(["apps"]);
        const kept = revision("kept");
        let switched = false;
        const switchOnce = () => {
            if (switched)
                return;
            switched = true;
            AppEntries.dirs = [files.path("apps"), files.path("more")];
        };
        AppEntries.scanned.connect(switchOnce);
        expectOneUpdate(() => files.write("apps/new.desktop", app("New")));
        AppEntries.scanned.disconnect(switchOnce);
        verify(switched, "a read was dropped");
        compare(ids(), ["kept", "new"]);
        compare(revision("kept"), kept);
    }

    function test_an_entry_is_found_by_its_id_else_by_one_differing_in_case_and_never_by_an_empty_name() {
        files.write("apps/org.kde.konsole.desktop", app("Konsole"));
        files.write("apps/kcm_kscreen.desktop", app("Anzeige", ["NoDisplay=true"]));
        readFrom(["apps"]);
        compare(AppEntries.byId("org.kde.konsole").name, "Konsole");
        compare(AppEntries.byId("org.kde.Konsole").name, "Konsole");
        compare(AppEntries.byId("kcm_kscreen").name, "Anzeige", "a NoDisplay entry too");
        compare(AppEntries.byId("org.kde.konsole.desktop"), null);
        compare(AppEntries.byId("missing"), null);
        compare(AppEntries.byId(""), null);
    }

    function test_an_entry_is_found_by_its_window_class_exactly_else_in_any_case_first_by_id_and_never_by_an_empty_one() {
        files.write("apps/a.desktop", app("A", ["StartupWMClass=shared"]));
        files.write("apps/b.desktop", app("B", ["StartupWMClass=shared"]));
        files.write("apps/x.desktop", app("X", ["StartupWMClass=Exact"]));
        files.write("apps/y.desktop", app("Y", ["StartupWMClass=exact"]));
        files.write("apps/none.desktop", app("None"));
        readFrom(["apps"]);
        compare(AppEntries.byWindowClass("shared").id, "a");
        compare(AppEntries.byWindowClass("SHARED").id, "a");
        compare(AppEntries.byWindowClass("Exact").id, "x");
        compare(AppEntries.byWindowClass("exact").id, "y");
        compare(AppEntries.byWindowClass("EXACT").id, "x");
        compare(AppEntries.byWindowClass("none"), null, "an entry without StartupWMClass has no window class");
        compare(AppEntries.byWindowClass(""), null);
    }

    function test_a_new_changed_or_removed_desktop_file_shows_with_one_update() {
        files.write("apps/first.desktop", app("First"));
        readFrom(["apps"]);
        expectOneUpdate(() => files.write("apps/second.desktop", app("Second")));
        compare(ids(), ["first", "second"]);
        expectOneUpdate(() => files.write("apps/second.desktop", app("Renamed")));
        compare(AppEntries.byId("second").name, "Renamed");
        expectOneUpdate(() => files.write("apps/second.desktop.part", app("Moved in")) && files.move("apps/second.desktop.part", "apps/second.desktop"));
        compare(AppEntries.byId("second").name, "Moved in");
        expectOneUpdate(() => files.remove("apps/second.desktop"));
        compare(ids(), ["first"]);
    }

    function test_a_file_in_a_new_subdirectory_shows_with_one_update_and_goes_with_it() {
        files.makeDir("apps");
        readFrom(["apps"]);
        expectOneUpdate(() => files.write("apps/kde/org.kde.dolphin.desktop", app("Dolphin")));
        compare(ids(), ["kde-org.kde.dolphin"]);
        expectOneUpdate(() => files.write("apps/kde/org.kde.kate.desktop", app("Kate")));
        compare(ids(), ["kde-org.kde.dolphin", "kde-org.kde.kate"]);
        expectOneUpdate(() => files.remove("apps/kde"));
        compare(ids(), []);
    }

    // As a package manager replaces a directory: removed and made again before AppEntries reads it.
    function test_a_directory_removed_and_made_again_at_once_is_watched_again() {
        files.write("apps/kde/org.kde.dolphin.desktop", app("Dolphin"));
        readFrom(["apps"]);
        expectOneUpdate(() => files.remove("apps/kde") && files.write("apps/kde/org.kde.kate.desktop", app("Kate")));
        compare(ids(), ["kde-org.kde.kate"]);
        expectOneUpdate(() => files.write("apps/kde/org.kde.dolphin.desktop", app("Dolphin")));
        compare(ids(), ["kde-org.kde.dolphin", "kde-org.kde.kate"]);
    }

    function test_fifty_new_files_at_once_show_with_one_update() {
        readFrom(["apps"]);
        expectOneUpdate(() => {
            for (let k = 0; k < 50; k++)
                files.write(`apps/app${k}.desktop`, app(`App ${k}`));
        });
        compare(AppEntries.entries.length, 50);
    }

    // As a package install writes its files one after another.
    function test_files_written_a_few_milliseconds_apart_show_with_one_update() {
        readFrom(["apps"]);
        expectOneUpdate(() => {
            for (let k = 0; k < 4; k++) {
                files.write(`apps/app${k}.desktop`, app(`App ${k}`));
                wait(settle / 10);
            }
        });
        compare(AppEntries.entries.length, 4);
    }

    function test_an_applications_directory_made_later_is_read_once_it_appears() {
        files.makeDir("home");
        readFrom(["home/.local/share/applications"]);
        expectOneUpdate(() => files.write("home/.local/share/applications/late.desktop", app("Late")));
        compare(ids(), ["late"]);
    }

    // Nothing watches the parent of a directory that is there, so only the directory's own watch sees it go.
    function test_an_applications_directory_moved_away_takes_its_entries_and_brings_them_back_once_it_returns() {
        files.write("home/apps/moved.desktop", app("Moved"));
        readFrom(["home/apps"]);
        expectOneUpdate(() => files.move("home/apps", "home/apps.old"));
        compare(ids(), []);
        expectOneUpdate(() => files.move("home/apps.old", "home/apps"));
        compare(ids(), ["moved"]);
    }

    // Their nearest common ancestor watches first for the missing one's name, then for both names.
    function test_an_applications_directory_removed_beside_a_missing_one_is_read_again_once_it_returns() {
        files.write("second/apps/back.desktop", app("Back"));
        readFrom(["first/apps", "second/apps"]);
        compare(ids(), ["back"]);
        expectOneUpdate(() => files.remove("second"));
        compare(ids(), []);
        expectOneUpdate(() => files.write("second/apps/back.desktop", app("Back")));
        compare(ids(), ["back"]);
    }

    function test_a_hidden_file_put_into_the_first_directory_later_takes_the_entry_away() {
        files.write("system/apps/masked.desktop", app("Masked"));
        files.makeDir("home/apps");
        readFrom(["home/apps", "system/apps"]);
        expectOneUpdate(() => files.write("home/apps/masked.desktop", app("Masked", ["Hidden=true"])));
        compare(ids(), []);
    }

    function test_a_file_written_again_alike_is_read_but_changes_nothing() {
        files.write("apps/same.desktop", app("Same"));
        readFrom(["apps"]);
        const scans = AppEntries.scans;
        files.write("apps/same.desktop", app("Same"));
        tryVerify(() => AppEntries.scans === scans + 1, 5000, "read again");
        wait(settle * 4);
        compare(changes.count, 0);
    }

    // As a NixOS rebuild swaps a profile's link to a new generation in the store.
    function test_a_link_swapped_on_the_way_to_a_directory_brings_its_new_entries_with_one_update() {
        files.write("store/gen1/share/applications/old.desktop", app("Old"));
        files.write("store/gen2/share/applications/new.desktop", app("New"));
        files.link(files.path("store/gen1"), "profile");
        readFrom(["profile/share/applications"]);
        compare(ids(), ["old"]);
        compare(AppEntries.byId("old").path, files.path("profile/share/applications/old.desktop"));
        expectOneUpdate(() => files.link(files.path("store/gen2"), "profile.next") && files.move("profile.next", "profile"));
        compare(ids(), ["new"]);
    }

    // The Nix store gives every file the same modification time, so a rebuild can bring a file of the same path and size
    // that only its inode tells apart.
    function test_a_file_swapped_in_under_the_same_path_size_and_time_is_read_anew() {
        files.write("store/gen1/share/applications/app.desktop", app("Old"));
        files.write("store/gen2/share/applications/app.desktop", app("New"));
        verify(files.setModified("store/gen1/share/applications/app.desktop", 1));
        verify(files.setModified("store/gen2/share/applications/app.desktop", 1));
        files.link(files.path("store/gen1"), "profile");
        readFrom(["profile/share/applications"]);
        compare(AppEntries.byId("app").name, "Old");
        expectOneUpdate(() => files.link(files.path("store/gen2"), "profile.next") && files.move("profile.next", "profile"));
        compare(AppEntries.byId("app").name, "New");
    }

    // As /etc/profiles/per-user/<user> goes through /etc/static, which a rebuild swaps.
    function test_a_link_further_up_a_chain_of_relative_links_swapped_brings_its_new_entries() {
        files.write("store/etc1/profiles/user/share/applications/one.desktop", app("One"));
        files.write("store/etc2/profiles/user/share/applications/two.desktop", app("Two"));
        files.link("../store/etc1", "etc/static");
        files.link("static/profiles", "etc/profiles");
        readFrom(["etc/profiles/user/share/applications"]);
        compare(ids(), ["one"]);
        expectOneUpdate(() => files.link("../store/etc2", "etc/static.next") && files.move("etc/static.next", "etc/static"));
        compare(ids(), ["two"]);
    }

    // The layout of a NixOS session: a missing applications directory in the data home, a profile that is a link into the
    // store, a package's directory in the store; around them everything that changes all day.
    function test_files_around_the_applications_directories_cause_no_read() {
        files.write("home/.local/share/recently-used.xbel", "<xbel/>");
        files.write("store/gen1/share/applications/old.desktop", app("Old"));
        files.write("store/pkg/share/applications/pkg.desktop", app("Pkg"));
        files.link(files.path("store/gen1"), "home/.nix-profile");
        readFrom(["home/.local/share/applications", "home/.nix-profile/share/applications", "store/pkg/share/applications"]);
        expectNoRead(() => files.write("home/.bash_history", "ls"), "a file in the home directory");
        expectNoRead(() => files.write("home/x", "") && files.remove("home/x"), "a file made and removed in the home directory");
        expectNoRead(() => files.write("home/.local/share/recently-used.xbel", "<xbel>more</xbel>"), "a document noted in the data home");
        expectNoRead(() => files.write("home/.local/share/recently-used.xbel.tmp", "<xbel/>") && files.move("home/.local/share/recently-used.xbel.tmp", "home/.local/share/recently-used.xbel"), "a document list saved by renaming");
        expectNoRead(() => files.write("store/other/share/applications/other.desktop", app("Other")), "a new path in the store");
        expectNoRead(() => files.write("store/pkg/share/doc/readme", "hi"), "a file beside the package's applications");
        expectNoRead(() => files.write("tmpfile", ""), "a file in the directory that holds the profile");
        expectNoRead(() => files.write("store/pkg/share/applications/mimeinfo.cache", "[MIME Cache]"), "a cache beside the entries");
        expectOneUpdate(() => files.write("store/pkg/share/applications/added.desktop", app("Added")));
        compare(ids(), ["added", "old", "pkg"]);
    }
}
