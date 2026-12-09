import QtQuick
import RektaShell.DBus
import Notices

// KDE's job view server, which plasmashell is in Plasma: programs that copy, move or download report their jobs to
// org.kde.JobViewServer (JobViewServerV2.requestView, then JobViewV3 per job), and KIO asks org.kde.kuiserver first
// whether such a server is there (kio's kdynamicjobtracker.cpp); without one it shows windows of its own. Each job
// arrives once its program first tells about it, as a JobNotice for the board. What a program sends lands at most once a
// second (the first change after a quiet second at once, then the newest), as the bar's title does; an end lands at
// once. A program that leaves the bus while its job runs has failed it, as in Plasma (jobsmodel_p.cpp:476–488). In any
// other session it owns nothing.
// ponytail: only the V2 server of KF6; KF5 programs (JobViewServer.requestView with JobViewV2) find none and show their
// own windows. jobUrlsChanged is never sent, so file managers mark no file as being copied.
QtObject {
    id: jobViews

    // XDG_SESSION_DESKTOP of the session the shell runs in.
    required property string sessionDesktop
    // The jobs by path; a program names its own paths, so the map has no prototype.
    property var jobs: Object.create(null)
    property int lastId: 0
    // Updates that wait for the throttle, by path.
    property var waiting: Object.create(null)
    property int interval: 1000

    // A job has arrived: the board takes it.
    signal arrived(JobNotice job)

    readonly property string serverXml: `
        <interface name="org.kde.JobViewServerV2">
          <method name="requestView">
            <arg name="desktopEntry" type="s" direction="in"/>
            <arg name="capabilities" type="i" direction="in"/>
            <arg name="hints" type="a{sv}" direction="in"/>
            <arg name="jobView" type="o" direction="out"/>
          </method>
        </interface>`
    readonly property string viewXml: `
        <interface name="org.kde.JobViewV3">
          <method name="terminate">
            <arg name="errorCode" type="u" direction="in"/>
            <arg name="errorMessage" type="s" direction="in"/>
            <arg name="hints" type="a{sv}" direction="in"/>
          </method>
          <method name="update">
            <arg name="properties" type="a{sv}" direction="in"/>
          </method>
          <signal name="updateRequested"/>
          <signal name="suspendRequested"/>
          <signal name="resumeRequested"/>
          <signal name="cancelRequested"/>
        </interface>`
    // KIO looks for the V2 server in kuiserver's introspection; requestView itself goes to org.kde.JobViewServer.
    readonly property string uiServerXml: `
        <interface name="org.kde.kuiserver">
          <method name="registerService">
            <arg name="service" type="s" direction="in"/>
            <arg name="objectPath" type="s" direction="in"/>
          </method>
          <method name="emitJobUrlsChanged"/>
          <method name="requiresJobTracker">
            <arg type="b" direction="out"/>
          </method>
          <method name="registeredJobContacts">
            <arg type="as" direction="out"/>
          </method>
          <signal name="jobUrlsChanged">
            <arg type="as"/>
          </signal>
          <signal name="requiresJobTrackerChanged">
            <arg type="b"/>
          </signal>
        </interface>` + serverXml

    readonly property DBusConnection server: DBusConnection {
        handler: (path, iface, member, args, reply, sender) => jobViews.answer(path, member, args, sender)
        onReceived: (sender, path, iface, member, args) => jobViews.ownerChanged(args[0], args[2])
    }

    readonly property DBusConnection uiServer: DBusConnection {
        handler: (path, iface, member) => jobViews.answerUiServer(member)
    }

    readonly property Component jobComponent: Component {
        JobNotice {}
    }

    readonly property Timer hold: Timer {
        interval: jobViews.interval

        onTriggered: jobViews.flush()
    }

    function answer(path: string, member: string, args: var, sender: string): var {
        if (member === "requestView")
            return requestView(args[0], args[1], args[2], sender);
        const job = jobs[path];
        if (!job || job.owner !== sender)
            return undefined;
        if (member === "update")
            update(path, args[0]);
        else if (member === "terminate")
            terminate(path, job, args[0], args[1]);
        return undefined;
    }

    function answerUiServer(member: string): var {
        if (member === "requiresJobTracker")
            return false;
        if (member === "registeredJobContacts")
            return [];
        if (member === "emitJobUrlsChanged")
            return undefined;
        throw new Error(`${member} is not offered here; ask org.kde.JobViewServer`);
    }

    function requestView(desktopEntry: string, capabilities: int, hints: var, sender: string): string {
        const path = `/JobViewServer/JobView_${++lastId}`;
        const job = jobComponent.createObject(jobViews, {
            owner: sender,
            desktopEntry,
            capabilities,
            appName: typeof hints["application-display-name"] === "string" ? hints["application-display-name"] : "",
            appIcon: typeof hints["application-icon-name"] === "string" ? hints["application-icon-name"] : "",
            passing: hints.transient === true
        }) as JobNotice;
        job.requested.connect(member => server.emitSignal(path, "org.kde.JobViewV3", member, [], ""));
        job.closed.connect(() => forget(path));
        jobs[path] = job;
        return path;
    }

    // Every update waits for the throttle with what else waits; with none waiting it lands at once.
    function update(path: string, properties: var) {
        waiting[path] = Object.assign(waiting[path] ?? Object.create(null), properties);
        if (!hold.running)
            flush();
    }

    function flush() {
        const landing = waiting;
        waiting = Object.create(null);
        const paths = Object.keys(landing).filter(path => jobs[path]);
        paths.forEach(path => land(jobs[path], landing[path]));
        if (paths.length > 0)
            hold.start();
    }

    // Its first news makes the job arrive.
    function land(job: JobNotice, properties: var) {
        job.apply(properties);
        if (job.announced)
            return;
        job.announced = true;
        arrived(job);
    }

    // What waits lands first. A job that ends before anything showed of it goes unseen, unless it failed.
    function terminate(path: string, job: JobNotice, errorCode: int, errorMessage: string) {
        const pending = waiting[path];
        delete waiting[path];
        if (pending || (!job.announced && errorCode > 1))
            land(job, pending ?? {});
        if (!job.announced) {
            forget(path);
            return;
        }
        job.end(errorCode, errorMessage);
    }

    // NameOwnerChanged(name, oldOwner, newOwner): a program that has left takes its running jobs with it.
    function ownerChanged(name: string, newOwner: string) {
        if (newOwner !== "")
            return;
        for (const path of Object.keys(jobs)) {
            if (jobs[path].owner === name && jobs[path].running)
                terminate(path, jobs[path], 2, "Die App wurde unerwartet beendet.");
        }
    }

    function forget(path: string) {
        const job = jobs[path];
        delete jobs[path];
        delete waiting[path];
        Qt.callLater(() => job.destroy());
    }

    Component.onCompleted: {
        if (sessionDesktop !== "rekta")
            return;
        server.listen("org.freedesktop.DBus", "NameOwnerChanged", "org.freedesktop.DBus", "/org/freedesktop/DBus");
        server.own("org.kde.JobViewServer", "/JobViewServer", serverXml + viewXml);
        uiServer.own("org.kde.kuiserver", "/JobViewServer", uiServerXml);
    }
}
