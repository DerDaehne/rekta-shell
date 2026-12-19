import RektaShell.DBus

// KWin's rekta-metahold as the shell asks it things. It holds the keys typed after a Meta until the Start has the
// keyboard; an effect KWin loaded before an update may not know the call, and then holds nothing either.
DBusConnection {
    function releaseKeys() {
        call("org.kde.KWin", "/RektaMetaHold", "org.kde.rekta.MetaHold", "releaseKeys", [], "");
    }
}
