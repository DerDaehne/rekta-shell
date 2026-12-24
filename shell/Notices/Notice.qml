import QtQuick

// A notification a program sent, as the board reads it. Its fields come from Received.js, all at once. It
// ends by closed(), once: expire() and dismiss() are the board's, a request of its program the server's.
QtObject {
    id: notice

    // The id its program knows it by; 0 for one that ran out before the shell restarted.
    required property int number
    property var fields: ({})
    readonly property string appName: fields.appName ?? ""
    readonly property string appIcon: fields.appIcon ?? ""
    readonly property string desktopEntry: fields.desktopEntry ?? ""
    readonly property string image: fields.image ?? ""
    readonly property string summary: fields.summary ?? ""
    readonly property string body: fields.body ?? ""
    readonly property int urgency: fields.urgency ?? NoticeBoard.Normal
    readonly property int expireTimeout: fields.expireTimeout ?? -1
    // An action leaves it open.
    readonly property bool resident: fields.resident ?? false
    // Its program calls it transient, a word QML keeps for itself: it toasts but stays out of the list.
    readonly property bool fleeting: fields.fleeting ?? false
    readonly property var hints: fields.hints ?? {}
    readonly property var actions: (fields.actionPairs ?? []).map(([identifier, text]) => ({ identifier, text, invoke: () => notice.invoked(identifier) }))

    // Kept over a restart of the shell: when it first arrived, and whether nobody had seen it.
    property bool lastGeneration: false
    property var time: undefined
    property bool unseen: false

    // 1 ran out, 2 dismissed, 3 closed by its program (NoticeBoard.CloseReason).
    signal closed(int reason)
    signal invoked(string identifier)
    // Its program replaced it, and all of its fields are in place.
    signal progressed

    function expire() {
        closed(NoticeBoard.Expired);
    }

    function dismiss() {
        closed(NoticeBoard.Dismissed);
    }
}
