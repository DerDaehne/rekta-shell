pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import Settings
import Start

// The shell's keyboard shortcuts, listed in the shell itself as Rekta lists an app's (navigation.md:705–706): a sheet
// with a row per shortcut, its words and its key, and "schließen" (Rekta's showcase, site/index.html:1027–1050). The
// keys of the session's shortcuts are read from kglobalaccel as it opens, so what the user bound shows; a shortcut with
// no key bound has no row. `?` outside a text field asks for it (navigation.md:697).
Sheet {
    id: keyMap

    required property var launcher
    // The shortcuts in their order: {text, component, action} for one kglobalaccel holds, {text, key} for Rekta's own.
    property var shortcuts: [
        {
            text: "den start öffnen oder schließen",
            component: "rekta-shell",
            action: "start"
        },
        {
            text: "zwischen fenstern wechseln",
            component: "kwin",
            action: "Walk Through Windows"
        },
        {
            text: "die fenster anders anordnen",
            component: "rekta-shell",
            action: "tiling",
            unused: !keyMap.tiles
        },
        {
            text: "die steuerung öffnen",
            component: "rekta-shell",
            action: "controls"
        },
        {
            text: "die meldungen öffnen",
            component: "rekta-shell",
            action: "notifications"
        },
        {
            text: "zur dringenden meldung gehen",
            component: "rekta-shell",
            action: "toast"
        },
        {
            text: "den zwischenablage-verlauf öffnen",
            component: "rekta-shell",
            action: "clipboard",
            unused: !keyMap.keepsClipboard
        },
        {
            text: "sperren",
            component: "ksmserver",
            action: "Lock Session"
        },
        {
            text: "abmelden, neu starten oder ausschalten",
            component: "ksmserver",
            action: "Log Out"
        },
        {
            text: "diese liste",
            key: "?"
        },
        {
            text: "zurück oder schließen, was offen ist",
            key: "Esc"
        },
        {
            text: "rückgängig machen",
            key: "Ctrl+Z"
        }
    ]
    // Whether a clipboard history is kept: only then the shell takes its keys.
    property bool keepsClipboard: false
    // Whether KWin tiles windows, asked with the keys: only then the shortcut for their arrangement does anything.
    property bool tiles: false
    // The keys kglobalaccel replied, by "component/action".
    property var bound: ({})
    readonly property var rows: shortcuts.filter(shortcut => !shortcut.unused).map(shortcut => ({
                text: shortcut.text,
                key: shortcut.key ?? bound[`${shortcut.component}/${shortcut.action}`] ?? ""
            })).filter(row => row.key !== "")

    // Shown for a held Meta rather than asked for: the surface then takes neither keys nor the pointer.
    property bool held: false

    // `?` asked for the list.
    signal asked

    function showAsked() {
        held = false;
        readKeys();
        show();
    }

    // A list asked for stays when a hold begins or ends.
    function showHeld() {
        if (open)
            return;
        held = true;
        readKeys();
        show();
    }

    function holdEnded() {
        if (held)
            close("");
    }

    function readKeys() {
        shortcuts.filter(shortcut => shortcut.action !== undefined && !shortcut.unused).forEach(readKey);
        launcher.ask("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", [TilingLayer.script], "s", values => {
            const began = !tiles && values[0] === true;
            tiles = values[0] === true;
            if (began)
                readKey(shortcuts.find(shortcut => shortcut.action === "tiling"));
        });
    }

    function readKey(shortcut: var) {
        launcher.ask("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", "shortcutKeys", [[shortcut.component, shortcut.action, "", ""]], "as", values => {
            bound = Object.assign({}, bound, {
                [`${shortcut.component}/${shortcut.action}`]: Rules.keyText(values)
            });
        });
    }

    // Outside a text field only, as there: a field takes the `?` it types before any layer sees it.
    function asksForList(event: KeyEvent): bool {
        const chord = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
        if (event.text !== "?" || chord || KeyLayers.surfaces.length > 0)
            return false;
        asked();
        return true;
    }

    kicker: "hilfe"
    title: "tastenkürzel"
    closeButton: false
    // Held, the keys go to the window underneath: no control may wear the ring that says they come to it.
    initialFocus: held ? rowList : null

    // Below the open toast's undo, as Rekta's showcase puts it (site.js:503–506).
    property var removeLayer

    Component.onCompleted: removeLayer = KeyLayers.on(5, event => keyMap.asksForList(event))

    Component.onDestruction: removeLayer()

    // The rows of a list: space alone parts them (`.rk-rows`, rekta.css:98–99).
    Column {
        id: rowList

        objectName: "rows"
        width: parent.width

        Repeater {
            model: keyMap.rows

            ShortcutRow {}
        }
    }

    Actions {
        width: parent.width

        Button {
            objectName: "schliessen"
            variant: "primary"
            text: "schließen"
            onClicked: keyMap.request("cancel")
        }
    }

    // `.rk-rows > li { justify-content: space-between; padding: space-s 0 }` (rekta.css:99), the key centred beside
    // the words (site.css:63).
    component ShortcutRow: Item {
        id: row

        required property var modelData

        width: parent.width
        implicitHeight: Math.max(words.implicitHeight, key.implicitHeight) + 2 * Tokens.spaceS
        Accessible.role: Accessible.StaticText
        Accessible.name: `${modelData.text}: ${modelData.key}`

        Body {
            id: words

            anchors.left: parent.left
            anchors.right: key.left
            anchors.rightMargin: Tokens.spaceM
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.text
        }

        KeyHint {
            id: key

            objectName: "key"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.key
        }
    }
}
