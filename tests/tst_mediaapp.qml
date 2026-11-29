import QtQuick
import QtTest
import DBusCounterpart
import RektaShell.Apps
import "../shell/services"

// The app of what plays, whose launch tile in the Start shows it: AppEntries over a directory the test writes, and
// Quickshell's MPRIS service with one player as the stand-in on the tests' import path.
TestCase {
    id: testCase

    name: "MediaApp"

    // Untyped: the linter reads Media against the real Quickshell, which knows nothing of the stand-ins.
    property var media
    property var player

    FileFixture {
        id: files
    }

    Component {
        id: mediaComponent

        Media {}
    }

    function app(name: string, more: var): string {
        return ["[Desktop Entry]", "Type=Application", `Name=${name}`, ...more, ""].join("\n");
    }

    // AppEntries reads a directory with Elisa, whose windows carry the class "elisa", and an app without a class.
    function initTestCase() {
        files.write("apps/org.kde.elisa.desktop", app("Elisa", ["StartupWMClass=elisa"]));
        files.write("apps/org.example.Plain.desktop", app("Plain", []));
        const scans = AppEntries.scans;
        AppEntries.dirs = [files.path("apps")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000);
    }

    function init() {
        failOnWarning(/./);
        media = createTemporaryObject(mediaComponent, testCase);
        player = media.player;
        player.identity = "";
        player.desktopEntry = "";
    }

    function test_a_desktop_entry_naming_an_entry_gives_that_entrys_id_whatever_its_case() {
        player.desktopEntry = "org.kde.elisa";
        compare(media.appId, "org.kde.elisa");
        player.desktopEntry = "org.kde.Elisa";
        compare(media.appId, "org.kde.elisa");
    }

    function test_a_desktop_entry_naming_a_window_class_gives_the_id_of_the_app_with_that_class() {
        player.desktopEntry = "elisa";
        compare(media.appId, "org.kde.elisa");
    }

    function test_an_unknown_desktop_entry_is_taken_as_the_id() {
        player.identity = "Elisa";
        player.desktopEntry = "mpv";
        compare(media.appId, "mpv");
    }

    function test_without_a_desktop_entry_the_players_name_finds_its_app() {
        player.identity = "Elisa";
        compare(media.appId, "org.kde.elisa");
    }

    function test_a_player_without_a_desktop_entry_or_a_known_name_has_no_app() {
        player.identity = "Some Player";
        compare(media.appId, "");
        player.identity = "";
        compare(media.appId, "", "an empty name finds no entry, though one has no window class");
    }

    function test_the_app_follows_an_entry_installed_while_the_player_plays() {
        player.desktopEntry = "latecomer";
        compare(media.appId, "latecomer");
        files.write("apps/org.example.Late.desktop", app("Late", ["StartupWMClass=latecomer"]));
        tryCompare(media, "appId", "org.example.Late", 5000);
        files.remove("apps/org.example.Late.desktop");
        tryCompare(media, "appId", "latecomer", 5000);
    }
}
