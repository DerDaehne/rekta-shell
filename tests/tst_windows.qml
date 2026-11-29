import QtQuick
import QtTest
import Quickshell
import DBusCounterpart
import RektaShell.Apps
import "../shell/services"

// The icon of a running window from its app's desktop entry, as Windows looks it up from the AppId Plasma's task manager
// gives: AppEntries over a directory the test writes, Quickshell's icon theme and libtaskmanager as stand-ins.
// Lint reads Quickshell's own types, which lack what the stand-ins add for the test.
// qmllint disable missing-property
TestCase {
    id: testCase

    name: "Windows"

    FileFixture {
        id: files
    }

    Windows {
        id: windows
    }

    // A binding over the icon, as a window's row holds one.
    QtObject {
        id: lateWindow

        readonly property string icon: windows.iconOf("org.example.Late")
    }

    function app(name: string, more: var): string {
        return ["[Desktop Entry]", "Type=Application", `Name=${name}`, ...more, ""].join("\n");
    }

    // Konsole, whose icon the theme has; Steam's game, known by the class of its windows; an app without a class.
    function initTestCase() {
        files.write("apps/org.kde.konsole.desktop", app("Konsole", ["Icon=utilities-terminal"]));
        files.write("apps/steam_app_730.desktop", app("Counter-Strike 2", ["Icon=steam_icon_730", "StartupWMClass=cs2"]));
        files.write("apps/org.example.Plain.desktop", app("Plain", ["Icon=plain"]));
        Quickshell.themeIcons = ["utilities-terminal", "steam_icon_730", "plain", "late"];
        const scans = AppEntries.scans;
        AppEntries.dirs = [files.path("apps")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000);
    }

    function test_a_window_shows_the_icon_of_the_entry_its_app_id_names() {
        compare(windows.iconOf("org.kde.konsole"), "image://icon/utilities-terminal");
    }

    function test_a_window_whose_app_id_is_its_class_shows_the_icon_of_the_entry_with_that_startup_class() {
        compare(windows.iconOf("cs2"), "image://icon/steam_icon_730");
    }

    function test_a_window_without_an_app_id_or_with_an_unknown_one_shows_no_icon() {
        compare(windows.iconOf(""), "", "though an entry has no class");
        compare(windows.iconOf("org.example.Unknown"), "");
    }

    function test_a_window_shows_its_icon_once_its_app_is_installed() {
        compare(lateWindow.icon, "");
        files.write("apps/org.example.Late.desktop", app("Late", ["Icon=late"]));
        tryCompare(lateWindow, "icon", "image://icon/late", 5000);
    }
}
