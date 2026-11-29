.pragma library

// The desktop entry a notification belongs to, found by its desktop-entry hint, else by its app name: the entry whose
// desktop file ID that is, else the one whose StartupWMClass it is, as an app without a hint often goes by its window
// class. `entries` is AppEntries; a notification with neither hint nor name is never looked up.
function entry(entries, desktopEntry, appName) {
    const name = desktopEntry || appName;
    return name ? entries.byId(name) ?? entries.byWindowClass(name) : null;
}

// What the app goes by: its app name, else its entry's name; empty when neither is known.
function sender(entries, desktopEntry, appName) {
    return appName || entry(entries, desktopEntry, "")?.name || "";
}
