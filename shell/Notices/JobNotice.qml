import QtQuick

// A job another program runs, a file transfer for one, as KDE's job view protocol tells it (org.kde.JobViewV3). It
// stands in for a notification on the board, so the board lists, toasts and removes it as one; on top it carries its
// progress, its status and the verbs that steer it (live.md:125–127). What the program sends is read through `apply`
// and `end`, field by field, and is never trusted for its type.
QtObject {
    id: job

    enum Capability {
        Killable = 1,
        Suspendable = 2
    }

    // The unique bus name of the program that asked for the view; only it may change the job.
    property string owner
    property string desktopEntry
    property string appName
    property string appIcon
    property int capabilities: 0
    // A job its program calls transient leaves without a word once it has done its work.
    property bool passing: false
    // Set once the board has it.
    property bool announced: false

    property string summary
    readonly property string body: errorText || infoMessage || amountWords()
    property string infoMessage
    property string errorText
    // 0 to 1, or -1 while the share is unknown.
    property real progress: -1
    property bool suspended: false
    // "", "done" or "failed" once the program has ended it.
    property string outcome: ""
    readonly property bool running: outcome === ""
    // A status of the status vocabulary and its word (states.md:186–188; colour.md:472).
    readonly property string status: outcome === "failed" ? "error" : outcome === "done" ? "success" : suspended ? "warning" : "info"
    readonly property string statusWord: ({ info: "aktiv", warning: "pausiert", success: "fertig", error: "fehlgeschlagen" })[status]

    property real totalFiles: 0
    property real processedFiles: 0
    property string destination
    property string current

    // The surface the board reads from a notification. A job never runs out by itself: the row keeps it.
    readonly property bool isJob: true
    readonly property int urgency: 1
    readonly property int expireTimeout: 0
    readonly property bool lastGeneration: false
    readonly property string image: ""
    readonly property var hints: ({})
    readonly property var actions: running ? verbs() : []

    // The view has gone: the board drops its row (2 = dismissed, 3 = closed by its program).
    signal closed(int reason)
    // Its progress, status or verbs changed.
    signal progressed
    // It ended with a fault; the board says so in a toast.
    signal failed
    // One of its verbs was pressed: "cancelRequested", "suspendRequested" or "resumeRequested".
    signal requested(string member)

    function verbs(): var {
        const offered = [];
        if (capabilities & JobNotice.Suspendable)
            offered.push(suspended ? verb("resume", "fortsetzen", "resumeRequested") : verb("suspend", "pausieren", "suspendRequested"));
        if (capabilities & JobNotice.Killable)
            offered.push(verb("cancel", "abbrechen", "cancelRequested"));
        return offered;
    }

    function verb(identifier: string, text: string, member: string): var {
        return { identifier, text, invoke: () => job.requested(member) };
    }

    // "3 von 10 dateien nach Downloads", "bild.iso nach Downloads": what moves and where to.
    function amountWords(): string {
        const several = processedFiles > 0 && processedFiles <= totalFiles ? `${processedFiles} von ${totalFiles} dateien` : `${totalFiles} dateien`;
        const what = totalFiles > 1 ? several : lastPart(current);
        return [what, destination !== "" ? `nach ${lastPart(destination)}` : ""].filter(part => part !== "").join(" ");
    }

    function lastPart(place: string): string {
        const parts = place.replace(/\/+$/, "").split("/");
        const last = parts[parts.length - 1];
        try {
            return decodeURIComponent(last);
        } catch (error) {
            return last;
        }
    }

    function text(value: var): string {
        return typeof value === "string" ? value : "";
    }

    // A count or an amount of bytes, which may pass 2^31.
    function count(value: var): real {
        const number = Number(value);
        return Number.isFinite(number) && number >= 0 ? number : 0;
    }

    function has(properties: var, key: string): bool {
        return Object.prototype.hasOwnProperty.call(properties, key);
    }

    // The first description field is what the job works on, the source of a copy; the second is where it goes.
    // One update(a{sv}) of the program, as kjobwidgets sends it (kuiserverv2jobtracker.cpp:371–435).
    function apply(properties: var) {
        if (!running)
            return;
        if (has(properties, "title"))
            summary = text(properties.title);
        if (has(properties, "infoMessage"))
            infoMessage = text(properties.infoMessage);
        if (has(properties, "destUrl"))
            destination = text(properties.destUrl);
        if (has(properties, "descriptionValue1"))
            current = text(properties.descriptionValue1);
        if (has(properties, "totalFiles"))
            totalFiles = count(properties.totalFiles);
        if (has(properties, "processedFiles"))
            processedFiles = count(properties.processedFiles);
        if (has(properties, "suspended"))
            suspended = properties.suspended === true;
        progress = shareOf(properties);
        progressed();
    }

    // The percent it names, else processed bytes against the total, else what it was.
    function shareOf(properties: var): real {
        if (has(properties, "percent"))
            return Math.min(1, count(properties.percent) / 100);
        const total = count(properties.totalBytes);
        if (total > 0 && has(properties, "processedBytes"))
            return Math.min(1, count(properties.processedBytes) / total);
        return progress;
    }

    // terminate(errorCode, errorMessage): 0 is done, 1 the person cancelling, which leaves without a word as Plasma has
    // it (job_p.cpp:298–318), as does a passing job that has done its work.
    function end(errorCode: int, errorMessage: string) {
        if (!running)
            return;
        if (errorCode === 1 || (errorCode === 0 && passing)) {
            outcome = "done";
            closed(3);
            return;
        }
        outcome = errorCode === 0 ? "done" : "failed";
        if (errorCode !== 0)
            errorText = errorMessage || "Der Auftrag ist fehlgeschlagen.";
        progressed();
        if (errorCode !== 0)
            failed();
    }

    function expire() {
    }

    // Taken out of the list: the shell forgets it, the program's job runs on.
    function dismiss() {
        closed(2);
    }
}
