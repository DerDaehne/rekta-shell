import QtQuick
import RektaShell.DBus
import RektaShell.Notices
import Notices

// org.freedesktop.Notifications (Desktop Notifications specification 1.2): what programs send becomes a Notice, handed
// on with arrived(), and what happens to it is told on the bus. It keeps no time; whoever shows a notice ends it. An
// action carries an activation token, so that its program may bring its own window forward.
QtObject {
    id: server

    required property string version
    required property NoticeFolder folder
    // Calls back with a token, or with "" where there is none.
    property var askToken: done => ActivationTokens.ask(done)
    // The icon of a program that names none itself.
    property var iconOf: (desktopEntry, appName) => ""
    // The open ones by number; in order of arrival, as JavaScript sorts such keys.
    property var open: Object.create(null)
    property int lastNumber: 0
    // Beyond it the oldest is dismissed, as in Plasma's server (abstractnotificationsmodel.cpp); the board shows no row
    // for some, so its own limit does not reach them.
    property int most: 1000

    // A program sent this, and does not know its number yet; one that is open already is replaced.
    signal coming(int number, var fields)
    signal arrived(Notice notice)
    // A notice came or went.
    signal changed

    readonly property string path: "/org/freedesktop/Notifications"
    readonly property string name: "org.freedesktop.Notifications"
    readonly property string xml: `
        <interface name="org.freedesktop.Notifications">
          <method name="Notify">
            <arg name="app_name" type="s" direction="in"/>
            <arg name="replaces_id" type="u" direction="in"/>
            <arg name="app_icon" type="s" direction="in"/>
            <arg name="summary" type="s" direction="in"/>
            <arg name="body" type="s" direction="in"/>
            <arg name="actions" type="as" direction="in"/>
            <arg name="hints" type="a{sv}" direction="in"/>
            <arg name="expire_timeout" type="i" direction="in"/>
            <arg name="id" type="u" direction="out"/>
          </method>
          <method name="CloseNotification">
            <arg name="id" type="u" direction="in"/>
          </method>
          <method name="GetCapabilities">
            <arg name="capabilities" type="as" direction="out"/>
          </method>
          <method name="GetServerInformation">
            <arg name="name" type="s" direction="out"/>
            <arg name="vendor" type="s" direction="out"/>
            <arg name="version" type="s" direction="out"/>
            <arg name="spec_version" type="s" direction="out"/>
          </method>
          <signal name="NotificationClosed">
            <arg name="id" type="u"/>
            <arg name="reason" type="u"/>
          </signal>
          <signal name="ActionInvoked">
            <arg name="id" type="u"/>
            <arg name="action_key" type="s"/>
          </signal>
          <signal name="ActivationToken">
            <arg name="id" type="u"/>
            <arg name="activation_token" type="s"/>
          </signal>
        </interface>`

    readonly property DBusConnection bus: DBusConnection {
        handler: (path, iface, member, args, reply) => server.answer(member, args, reply)
    }

    readonly property Component noticeComponent: Component {
        Notice {}
    }

    function serve() {
        bus.own(name, path, xml);
    }

    function answer(member: string, args: var, reply: var): var {
        if (member === "Notify")
            return notify(args, reply);
        if (member === "CloseNotification")
            open[args[0]]?.closed(NoticeBoard.CloseRequested);
        else if (member === "GetCapabilities")
            return ["body", "actions", "icon-static"];
        else if (member === "GetServerInformation")
            return ["rekta-shell", "Rekta", version, "1.2"];
        return undefined;
    }

    // The program learns the number first: a notice nobody sees closes as it arrives.
    function notify(args: var, reply: var): var {
        const fields = Received.fields(args, data => folder.keepPicture(data));
        fields.appIcon = fields.appIcon || iconOf(fields.desktopEntry, fields.appName);
        const replaced = open[args[1]];
        const number = replaced?.number ?? ++lastNumber;
        coming(number, fields);
        reply.send(null, number);
        if (replaced) {
            replaced.fields = fields;
            replaced.progressed();
            return reply;
        }
        const notice = add(number, fields);
        Object.values(open).slice(0, -most).forEach(oldest => oldest.dismiss());
        arrived(notice);
        return reply;
    }

    // Number 0 is of one that ran out before a restart, which its program knows no more.
    function add(number: int, fields: var): Notice {
        const notice = noticeComponent.createObject(server, { number, fields }) as Notice;
        notice.closed.connect(reason => forget(notice, reason));
        notice.invoked.connect(identifier => invoke(notice, identifier));
        if (number > 0)
            open[number] = notice;
        changed();
        return notice;
    }

    function forget(notice: Notice, reason: int) {
        if (open[notice.number] === notice) {
            delete open[notice.number];
            tell("NotificationClosed", [notice.number, reason], "uu");
        }
        changed();
        Qt.callLater(() => notice.destroy());
    }

    // The notice goes at once; its program hears of it once the token is there: first the token, then the action.
    function invoke(notice: Notice, identifier: string) {
        const number = notice.number;
        const goes = !notice.resident;
        askToken(token => {
            if (token !== "")
                tell("ActivationToken", [number, token], "us");
            tell("ActionInvoked", [number, identifier], "us");
            if (goes)
                tell("NotificationClosed", [number, NoticeBoard.Dismissed], "uu");
        });
        if (!goes)
            return;
        delete open[number];
        notice.dismiss();
    }

    function tell(member: string, args: var, signature: string) {
        bus.emitSignal(path, name, member, args, signature);
    }
}
