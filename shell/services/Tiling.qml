import QtQml
import Rekta
import RektaShell.DBus
import Settings

// Tiling as the person chose it, for the screens there are: a kwinrc of the rekta session's own, beside the person's,
// which KWin reads anew on a call. KWin arranges every window again on a change, so nothing is written while the file
// already says the same for every screen, as when the shell starts or a screen goes.
QtObject {
    id: tiling

    required property Layers settings
    // The screens there are, each with a name, a width and a height.
    required property var screens
    // The running windows (Windows): active, the one that has the keyboard, or null.
    required property var windows
    // The kwinrc: text(), and setText(), which returns once it is written.
    required property var file
    // XDG_SESSION_DESKTOP of the session the shell runs in.
    required property string sessionDesktop

    readonly property var gaps: ({ narrow: Tokens.spaceS, wide: Tokens.spaceM })
    readonly property var choices: TilingLayer.choicesOf(settings)
    readonly property string wanted: TilingLayer.textOf(Array.from(screens), choices, gaps)
    readonly property string faults: TilingLayer.faultsOf(settings).join("\n")

    // The settings file cannot take the switch.
    signal refused

    function write() {
        const present = Array.from(screens);
        if (sessionDesktop !== "rekta" || TilingLayer.same(file.text(), wanted, present))
            return;
        file.setText(wanted);
        kwin.call("org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure", [], "");
    }

    // Changes the setting for the format of the screen the active window is on, while windows tile.
    function switchArrangement() {
        const screen = Array.from(screens).find(screen => windows.active?.isOn(screen));
        if (!screen)
            return;
        kwin.call("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", [TilingLayer.script], "s", (error, values) => {
            if (!error && values[0] === true)
                tiling.switchFormat(TilingLayer.settingOf(screen));
        });
    }

    function switchFormat(key: string) {
        const other = TilingLayer.otherOf(key, TilingLayer.choiceOf(settings, key).value);
        if (other !== "" && !settings.set(key, other))
            refused();
    }

    readonly property DBusConnection kwin: DBusConnection {}

    // A screen that turns or comes changes in several steps, which make one file.
    readonly property Timer settling: Timer {
        interval: 200
        onTriggered: tiling.write()
    }

    onWantedChanged: settling.restart()
    onChoicesChanged: Qt.callLater(write)
    onFaultsChanged: {
        if (faults !== "")
            faults.split("\n").forEach(fault => console.warn(`rekta-shell: settings: ${fault}`));
    }
}
