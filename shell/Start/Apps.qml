import QtQuick
import Quickshell
import RektaShell.Apps

// The installed apps this desktop shows, A–Z, one list for every place that lists or searches them: the desktop entries
// AppEntries reads, less those whose OnlyShowIn or NotShowIn keeps them from XDG_CURRENT_DESKTOP. The shell hands it its
// Launcher and Usage to start apps with; the settings app only lists them and hands neither.
Scope {
    id: apps

    property var launcher: null
    property var usage: null
    // {id, name, genericName, keywords, exec, icon, iconName, implements, launch(), actions}; null until the entries have
    // been read once. `iconName` is the icon as the file names it, `implements` the D-Bus interfaces its Implements key
    // lists, `actions` are the app's desktop actions as the action registry lists them (Rules.desktopActions).
    property var list: null
    // The System Settings pages, shaped alike; they have no place in `list`, their entries carry NoDisplay.
    property var settings: []
    // What the last read made of each app and each page, {revision, item} by desktop file ID.
    property var appRecords: new Map()
    property var pageRecords: new Map()
    // The icon path of each name looked up, by name; empty where no theme has the icon.
    property var iconPaths: new Map()

    // `entry` is an AppEntries record; `paths` gathers the icons this read looked up. An item carries the words the search
    // finds it by, read once here: splitting them is most of a search's work.
    function describe(entry: var, exec: string, paths: var): var {
        const item = {
            id: entry.id,
            name: entry.name,
            genericName: entry.genericName,
            keywords: entry.keywords,
            exec: exec,
            icon: iconPath(entry.icon, paths),
            iconName: entry.icon,
            implements: entry.implements,
            actions: Rules.desktopActions(entry, Rules.busName(entry), apps.launcher),
            launch: () => {
                apps.launcher.launch(entry);
                apps.usage.count(entry.id);
            }
        };
        item.wordLine = Rules.wordLineOf(item);
        return item;
    }

    // Quickshell looks an icon up in the theme on the GUI thread, so a name looked up once is not looked up again while an
    // entry names it, found or not: a missing name walks every directory of every theme, some 20 ms, once Qt's cache of
    // 100 icons has let it go, as one search in the Start with many hits already does.
    // ponytail: an icon a theme gains while its app stays listed shows once the app is listed anew or the shell
    // restarts; look missing names up again when the apps change, should that show.
    function iconPath(name: string, paths: var): string {
        const path = iconPaths.get(name) ?? Quickshell.iconPath(name, true);
        paths.set(name, path);
        return path;
    }

    // The entries as describe() makes them, each of the same revision as in `records` (the last read's) keeping its item
    // undescribed: {items, records}, `records` this read's by desktop file ID.
    function describeAll(entries: var, execOf: var, records: var, paths: var): var {
        const next = new Map();
        for (const entry of entries) {
            let record = records.get(entry.id);
            if (record !== undefined && record.revision === entry.revision)
                paths.set(entry.icon, record.item.icon);
            else
                record = {
                    revision: entry.revision,
                    item: describe(entry, execOf(entry), paths)
                };
            next.set(entry.id, record);
        }
        return {
            items: Array.from(next.values(), record => record.item),
            records: next
        };
    }

    // `entries` are AppEntries' records, hidden ones too: the pages carry NoDisplay. The lists change only when what they
    // hold does.
    function read(entries: var) {
        const desktop = Quickshell.env("XDG_CURRENT_DESKTOP");
        const paths = new Map();
        const listed = describeAll(Rules.listedApps(entries.filter(entry => !entry.noDisplay), desktop), entry => Rules.programName(entry.command), appRecords, paths);
        const shown = describeAll(Rules.listedApps(entries.filter(entry => Rules.isSettingsPage(entry.id)), desktop), () => "", pageRecords, paths);
        appRecords = listed.records;
        pageRecords = shown.records;
        iconPaths = paths;
        if (!Rules.sameItems(listed.items, list))
            list = listed.items;
        if (!Rules.sameItems(shown.items, settings))
            settings = shown.items;
    }

    Component.onCompleted: {
        if (AppEntries.ready)
            read(AppEntries.entries);
    }

    Connections {
        target: AppEntries

        function onEntriesChanged() {
            apps.read(AppEntries.entries);
        }
    }
}
