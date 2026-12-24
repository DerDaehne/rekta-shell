import QtCore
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
    // The kwinrc: text(), and setText(), which returns once it is written or has set writeFailed.
    required property var file
    // The screen a switch is about while no window is active.
    required property var primaryScreen
    // XDG_SESSION_DESKTOP of the session the shell runs in.
    required property string sessionDesktop

    // Whether the script that tiles is on this machine; asked anew each time, as it may come while the shell runs.
    property var isInstalled: () => StandardPaths.locate(StandardPaths.GenericDataLocation, TilingLayer.scriptFile).toString() !== ""

    readonly property var gaps: TilingLayer.gapsOf(Tokens)
    readonly property var choices: TilingLayer.choicesOf(settings)
    readonly property string wanted: TilingLayer.textOf(Array.from(screens), choices, gaps)
    readonly property string faults: TilingLayer.faultsOf(settings).join("\n")

    // A switch came to nothing, as this file cannot be written.
    signal refused(string file)
    // What a switch came to on that screen, for the person: an icon and how windows tile there now, or why nothing
    // changed.
    signal told(string icon, string text, var screen)

    // A broken settings.json does not say that the person changed their mind: the last choice holds.
    function write() {
        file.writeFailed = false;
        if (settings.fault === "broken")
            return;
        const present = Array.from(screens);
        if (sessionDesktop !== "rekta" || TilingLayer.same(file.text(), wanted, present))
            return;
        file.setText(wanted);
        if (file.writeFailed)
            return;
        kwin.call("org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure", [], "");
    }

    // Changes the setting for the format of the screen the active window is on, while windows tile. KWin is only asked
    // whether they do; the answer comes before it arranges anything.
    function switchArrangement() {
        const screen = Array.from(screens).find(screen => windows.active?.isOn(screen)) ?? primaryScreen;
        if (!screen)
            return;
        kwin.call("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", [TilingLayer.script], "s", (error, values) => {
            if (!error && values[0] === true)
                tiling.switchOn(screen);
            else
                tiling.told("window", isInstalled() ? "kacheln ist aus" : TilingLayer.notInstalled, screen);
        });
    }

    function switchOn(screen: var) {
        const key = TilingLayer.settingOf(screen);
        const chosen = TilingLayer.choiceOf(settings, key).value;
        const other = TilingLayer.otherOf(key, chosen);
        if (other === "")
            told("window", "fenster kacheln hier nicht", screen);
        else if (!settings.set(key, other))
            refused("settings.json");
        else if (!reachesKWin())
            takeBack(key, chosen);
        else
            told(`arrangement-${other}`, TilingLayer.words[other], screen);
    }

    function reachesKWin(): bool {
        write();
        return !file.writeFailed;
    }

    // The settings say what applies.
    function takeBack(key: string, chosen: string) {
        settings.set(key, chosen);
        refused("kwinrc");
    }

    readonly property DBusConnection kwin: DBusConnection {}

    // A screen that turns or comes changes in several steps, which make one file.
    readonly property Timer settling: Timer {
        interval: 200
        onTriggered: tiling.write()
    }

    onWantedChanged: settling.restart()
    // A tall screen that goes writes nothing; coming back wide, it leaves `wanted` as it is but not the file.
    onScreensChanged: settling.restart()
    onChoicesChanged: Qt.callLater(write)
    onFaultsChanged: {
        if (faults !== "")
            faults.split("\n").forEach(fault => console.warn(`rekta-shell: settings: ${fault}`));
    }
}
