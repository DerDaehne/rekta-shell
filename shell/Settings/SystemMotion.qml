import QtQuick
import Quickshell
import Quickshell.Io
import Rekta
import RektaShell.DBus

// Follows KDE's animation speed: a factor of 0 ("instant") means the user asked for no motion. Like KWin, which steps
// the windows back, it reads kdeglobals as it starts and again when KDE announces a change there, never on a mere change
// of the file: a factor KWin has not taken would split reduced motion between the shell and the windows.
Scope {
    id: systemMotion

    function follow(reduced: bool) {
        if (Prefs.systemReducedMotion !== reduced)
            console.info(`Reduced motion from KDE's animation speed: ${reduced}`);
        Prefs.systemReducedMotion = reduced;
    }

    FileView {
        id: kdeglobals

        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/kdeglobals`
        printErrors: false

        onLoaded: systemMotion.follow(Kdeglobals.animationFactor(text()) === 0)
        onLoadFailed: systemMotion.follow(false)
    }

    DBusConnection {
        id: kconfig

        onReceived: kdeglobals.reload()
        Component.onCompleted: kconfig.listen("org.kde.kconfig.notify", "ConfigChanged", "", "/kdeglobals")
    }
}
