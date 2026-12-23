import QtQuick

// What the shell shows and holds now, for other programs (rekta.State1, which ActionsInterface offers beside its
// actions): its look, "nicht stören" and its end, the surfaces that show, the one that holds the keyboard, the kind of
// toast that stands and the count "meldungen" shows. Only states, never content: nothing of a notification but whether
// a toast is one, no window title, no app, no clipboard; every word comes from a list here. `propertiesChanged` names
// the properties whose value differs from the one last announced, once per turn of the event loop.
QtObject {
    required property bool dark
    // The rest of its look as Rekta's preferences resolve it, so a window KWin draws for the shell looks as it does.
    required property bool dusk
    required property bool black
    required property bool moreContrast
    required property bool reducedTransparency
    required property bool doNotDisturb
    // When "nicht stören" ends, in ms since the epoch; 0 for no end.
    required property real doNotDisturbEnds
    required property int unseen
    // The surfaces as their hosts tell them, [{name, open, keyboard}], several bars' each with its own; a name that is not
    // in surfaceNames is never told.
    required property var surfaces
    // The toast that stands, or null.
    required property var toast
    required property bool toastHasKeyboard

    readonly property string interfaceName: "rekta.State1"
    // In the order Open lists them and the keyboard is looked for.
    readonly property list<string> surfaceNames: ["start", "controls", "notifications", "session", "key-map", "clipboard", "calendar", "background", "more"]
    readonly property var values: ({
            Version: 1,
            Dark: dark,
            Dusk: dusk,
            Black: black,
            MoreContrast: moreContrast,
            ReducedTransparency: reducedTransparency,
            DoNotDisturb: doNotDisturb,
            DoNotDisturbEnds: doNotDisturb ? Math.round(doNotDisturbEnds) : 0,
            Open: surfaceNames.filter(name => surfaces.some(surface => surface.name === name && surface.open)),
            Focus: focused(),
            Toast: toast === null ? "" : toast.notification ? "notification" : "shell",
            UnseenNotifications: unseen
        })
    // What the last change named, or what there was at the start.
    property var announced: null
    // Properties.GetAll reads them as typed here; PropertiesChanged only names them (invalidates). Each property says so
    // itself, as busctl reads no annotation of the interface.
    // ponytail: a reader asks again after each change; a call of the D-Bus module that types the changed values as
    // GetAll does would send them along.
    readonly property string interfaceXml: `
        <interface name="${interfaceName}">
          <property name="Version" type="u" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="const"/>
          </property>
          <property name="Dark" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="Dusk" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="Black" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="MoreContrast" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="ReducedTransparency" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="DoNotDisturb" type="b" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="DoNotDisturbEnds" type="x" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="Open" type="as" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="Focus" type="s" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="Toast" type="s" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
          <property name="UnseenNotifications" type="u" access="read">
            <annotation name="org.freedesktop.DBus.Property.EmitsChangedSignal" value="invalidates"/>
          </property>
        </interface>`

    signal propertiesChanged(list<string> names)

    // The surface whose window holds the keyboard, "toast" for the toast, "" for a window of another program or none.
    function focused(): string {
        if (toastHasKeyboard)
            return "toast";
        return surfaceNames.find(name => surfaces.some(surface => surface.name === name && surface.keyboard)) ?? "";
    }

    function answer(member: string): var {
        if (!Object.keys(values).includes(member))
            throw new Error(`${member} is not part of ${interfaceName}`);
        return values[member];
    }

    function announce() {
        const now = values;
        const changed = Object.keys(now).filter(name => JSON.stringify(now[name]) !== JSON.stringify(announced[name]));
        announced = now;
        if (changed.length > 0)
            propertiesChanged(changed);
    }

    onValuesChanged: Qt.callLater(announce)
    Component.onCompleted: announced = values
}
