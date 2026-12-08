pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import RektaShell.Apps
import org.kde.taskmanager as TaskManager
import State

// The running windows, one model for every surface that shows them: libtaskmanager's TasksModel over KWin's window
// management, every window on its own row. The rows keep the order KWin gives: a sorted model would hand its rows other
// windows on every switch, one property at a time, and whatever shows a row would show another window for a moment.
Scope {
    id: windows

    // The window that has the keyboard, or null.
    readonly property Entry active: {
        for (let i = 0; i < entries.count; i++) {
            const entry = entries.objectAt(i) as Entry;
            if (entry?.active)
                return entry;
        }
        return null;
    }
    // The id of the current virtual desktop.
    readonly property var desktop: desktopInfo.currentDesktop
    // Every window, without the launch notices the model lists beside them, the one used last first (Front.lastUsedFirst).
    // It sorts again only when a window comes or goes, or when one is activated or raised; a title changes nothing here.
    readonly property list<Entry> all: {
        const found = [];
        for (let i = 0; i < entries.count; i++) {
            const entry = entries.objectAt(i) as Entry;
            if (entry?.isWindow)
                found.push(entry);
        }
        return Front.lastUsedFirst(found);
    }

    // An image URL for the icon of the app Plasma's task manager names by `appId`: by its desktop file ID where it knows
    // the app, else by the window's class; empty without an entry. In a binding it follows the entries as they change.
    function iconOf(appId: string): string {
        const entry = AppEntries.ready ? AppEntries.byId(appId) ?? AppEntries.byWindowClass(appId) : null;
        return entry ? Quickshell.iconPath(entry.icon, true) : "";
    }

    // The window in front on this screen and the current virtual desktop, or null (Front.windowOn).
    function frontOn(shellScreen: ShellScreen): Entry {
        return Front.windowOn(Array.from(all), shellScreen, desktopInfo.currentDesktop);
    }

    // The `count` windows used last on this screen and the current virtual desktop, the one used last first.
    function recentOn(shellScreen: ShellScreen, count: int): list<Entry> {
        return Front.recentOn(Array.from(all), shellScreen, desktopInfo.currentDesktop, count);
    }

    // Whether the window in front on this screen fills it: the bar and the toasts give way to it, the display stands
    // alone. It stays in front while a surface of the shell has the keyboard: a bar or Start mapped over it would then
    // be the window under the pointer that KWin hands the keyboard back to (mouse precedence), which takes none, and the
    // window would stay below the bar.
    function fullScreenOn(shellScreen: ShellScreen): bool {
        return frontOn(shellScreen)?.fullScreen ?? false;
    }

    // One window as the surfaces need it.
    component Entry: QtObject {
        required property var model
        required property int index
        required property TaskManager.TasksModel tasks
        readonly property bool isWindow: model.IsWindow === true
        readonly property bool active: model.IsActive === true
        readonly property bool minimized: model.IsMinimized === true
        readonly property bool onAllDesktops: model.IsOnAllVirtualDesktops === true
        // The ids of the virtual desktops it stands on.
        readonly property var desktops: model.VirtualDesktops ?? []
        readonly property string app: model.AppName || model.AppId || ""
        // The ID of its app's desktop entry, as "org.kde.konsole".
        readonly property string appId: model.AppId ?? ""
        readonly property string title: model.display ?? ""
        readonly property bool fullScreen: model.IsFullScreen === true
        // The geometry of the screen the window is on.
        readonly property rect screen: model.ScreenGeometry ?? Qt.rect(0, 0, 0, 0)
        // When the shell saw it activated, in ms since the epoch; 0 when it has not. libtaskmanager keeps this time but
        // announces only that the window became active, so the time is taken anew then.
        property real lastActivated: model.LastActivated?.getTime() || 0
        readonly property int stackingOrder: model.StackingOrder ?? 0
        // The window's UUID, which its live preview asks for.
        readonly property string uuid: model.WinIdList?.[0] ?? ""
        // KWin draws it. KWin announces a window before it maps it, and can stream it only from then on.
        readonly property bool mapped: model.IsMapped === true
        // An image URL for its app's icon from the app's desktop entry, empty without one.
        readonly property string icon: windows.iconOf(appId)

        function isOn(shellScreen: ShellScreen): bool {
            return shellScreen !== null && screen.x === shellScreen.x && screen.y === shellScreen.y;
        }

        // Brings it to the front, on its virtual desktop, out of minimised.
        function activate() {
            tasks.requestActivate(tasks.makeModelIndex(index));
        }

        // Minimises it, or brings it back when it is minimised.
        function toggleMinimized() {
            tasks.requestToggleMinimized(tasks.makeModelIndex(index));
        }

        onActiveChanged: {
            if (active)
                lastActivated = Date.now();
        }
    }

    TaskManager.VirtualDesktopInfo {
        id: desktopInfo
    }

    TaskManager.TasksModel {
        id: tasksModel

        groupMode: TaskManager.TasksModel.GroupDisabled
        sortMode: TaskManager.TasksModel.SortDisabled
    }

    Instantiator {
        id: entries

        model: tasksModel

        delegate: Entry {
            tasks: tasksModel
        }
    }
}
