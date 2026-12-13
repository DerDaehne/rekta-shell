import QtQuick
import Rekta

// The splash of the rekta session, one window per screen: the ground of the shell it fades onto, the word and the large
// busy line across the middle. The wait lasts until KSplash closes the window, so the line runs in every stage.
Rectangle {
    id: root

    // Set by KSplash as the session starts; the splash looks the same in each stage.
    property int stage
    property var settingsFiles: settingsFilesOf(Qt.application.arguments)

    // The starter appends the Nix defaults, settings.json and kdeglobals after the package.
    function settingsFilesOf(commandLine: list<string>): list<string> {
        return commandLine.slice(-3);
    }

    color: Tokens.color.bg

    SplashPrefs {
        paths: root.settingsFiles
    }

    BusyLineLarge {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        text: "rekta"
    }
}
