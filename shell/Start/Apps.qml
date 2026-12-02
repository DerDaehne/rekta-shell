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

    // `record` is an AppEntries record; `paths` gathers the icons this read looked up. An item carries the words the search
    // finds it by, read once here: splitting them is most of a search's work.
    function describe(record: var, exec: string, paths: var): var {
        // A record of AppEntries.entries is a view of its place in that list, which shows another entry once one with an
        // earlier ID comes or goes (Qt 6.12 reference objects); the item outlives this read, so it keeps a copy.
        const entry = JSON.parse(JSON.stringify(record));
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

    // The entries `wanted` keeps, A–Z, as describe() makes them: {items, records}, `records` this read's by desktop file ID.
    // One of the same revision as in `records` (the last read's) keeps its item and its place in `items` (the last read's
    // list); only the others are described and put in place, as sorting them all made most of a read's garbage.
    function relist(entries: var, wanted: var, execOf: var, items: var, records: var, paths: var): var {
        const next = new Map();
        const fresh = [];
        for (const entry of entries) {
            const record = records.get(entry.id);
            if (record !== undefined && record.revision === entry.revision) {
                paths.set(entry.icon, record.item.icon);
                next.set(entry.id, record);
            } else if (wanted(entry)) {
                const item = describe(entry, execOf(entry), paths);
                next.set(entry.id, {
                    revision: entry.revision,
                    item: item
                });
                fresh.push(item);
            }
        }
        const listed = (items ?? []).filter(item => next.get(item.id)?.item === item);
        for (const item of fresh)
            listed.splice(Rules.placeByName(listed, item), 0, item);
        return {
            items: listed,
            records: next
        };
    }

    // `entries` are AppEntries' records, hidden ones too: the pages carry NoDisplay. The lists change only when what they
    // hold does.
    function read(entries: var) {
        const desktops = Rules.currentDesktops(Quickshell.env("XDG_CURRENT_DESKTOP"));
        const paths = new Map();
        const listed = relist(entries, entry => !entry.noDisplay && Rules.shown(entry, desktops), entry => Rules.programName(entry.command), list, appRecords, paths);
        const shown = relist(entries, entry => Rules.isSettingsPage(entry.id) && Rules.shown(entry, desktops), () => "", settings, pageRecords, paths);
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
