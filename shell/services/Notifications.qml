import QtQuick
import Quickshell
import RektaShell.Apps
import RektaShell.Notices
import Notices
import Rekta

// The session's notification server: it owns org.freedesktop.Notifications, and the board makes toasts and the list of
// what it receives. The board ends each notification. A press on a notification with a default action tells its app,
// which brings itself forward; without one, or on a row of the list that ran out, the shell does: its window, or else the
// app started from its desktop entry. The jobs of programs (JobViews) come to the same board.
Scope {
    id: notifications

    required property Toaster toaster
    required property Windows windows
    required property Launcher launcher
    property bool quiet: false
    readonly property string sessionDesktop: Quickshell.env("XDG_SESSION_DESKTOP") ?? ""
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? ""
    readonly property NoticeBoard board: noticeBoard

    // A toast begins.
    signal sounding(var notification)
    signal workFailed

    // ponytail: counted when the notifications change; a change of the desktop entries alone recounts at the next one.
    // The desktop file ID of the app a notification comes from: the entry its hint names, else the one its name fits.
    function appIdOf(desktopEntry: string, appName: string): string {
        const entry = Lookup.entry(AppEntries, desktopEntry, appName);
        return entry?.id ?? desktopEntry.replace(/\.desktop$/, "");
    }

    function senderOf(desktopEntry: string, appName: string): string {
        return Lookup.sender(AppEntries, desktopEntry, appName);
    }

    function bringForward(desktopEntry: string, appName: string) {
        const entry = Lookup.entry(AppEntries, desktopEntry, appName);
        const id = entry?.id ?? desktopEntry;
        const window = Array.from(windows.all).find(other => other.appId === id);
        if (window)
            window.activate();
        else if (entry)
            launcher.launch(entry);
    }

    function iconOf(desktopEntry: string, appName: string): string {
        return Lookup.entry(AppEntries, desktopEntry, appName)?.icon ?? "";
    }

    NoticeServer {
        id: noticeServer

        version: Quickshell.env("REKTA_VERSION") || "unknown"
        iconOf: (desktopEntry, appName) => notifications.iconOf(desktopEntry, appName)
        folder: NoticeFolder {
            path: notifications.runtimeDir && `${notifications.runtimeDir}/rekta-shell/notices`
        }

        onArrived: notice => noticeBoard.arrive(notice)
    }

    NoticeKeeper {
        id: keeper

        sessionDesktop: notifications.sessionDesktop
        sessionId: Quickshell.env("XDG_SESSION_ID") ?? ""
        board: noticeBoard
        server: noticeServer
    }

    Component.onCompleted: keeper.start()

    // File transfers and other jobs of programs come to the board as notifications do; one without an icon of its own
    // takes its app's, as a notification does.
    JobViews {
        sessionDesktop: notifications.sessionDesktop

        onArrived: job => {
            if (!job.appIcon)
                job.appIcon = notifications.iconOf(job.desktopEntry, job.appName);
            noticeBoard.arrive(job);
        }
    }

    NoticeBoard {
        id: noticeBoard

        toaster: notifications.toaster
        quiet: notifications.quiet
        appOf: (desktopEntry, appName) => notifications.appIdOf(desktopEntry, appName)
        senderOf: (desktopEntry, appName) => notifications.senderOf(desktopEntry, appName)
        iconUrl: name => Quickshell.iconPath(name, true)

        onAppWanted: (desktopEntry, appName) => notifications.bringForward(desktopEntry, appName)
        onSounding: notification => notifications.sounding(notification)
        onWorkFailed: notifications.workFailed()
    }
}
