pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import RektaShell.DBus
import State
import Settings

// The facet "steuerung": the session's settings that act at once, as rows of toggles, segments and buttons. Its areas
// are opener tiles in one grid at its foot, in a fixed order, ton, netz, bluetooth, "nicht stören", akku, anzeige, sitzung:
// a tile says how its area stands and opens the area's level, which covers the panel below its head
// (states.md:306–379); a tile never changes data. What is used most stands above the grid, from the top: what a media
// player plays while it plays, the output's mute button and volume, each display's brightness, and "dunkel" as a toggle
// button. The free space lies between the two, and a panel taller than its room scrolls as one, the grid last. The host
// runs what the rows ask for and feeds back the state they show. In ton each kind has two rows, a select of its devices,
// then a button that mutes before the volume slider; between the output and the input each stream another program
// plays has a row with a button and a slider of its own; in anzeige each display that can be dimmed has a slider. netz,
// bluetooth and "nicht stören" start with their toggle switch (states.md:313–315); while it is on, the strongest wireless
// networks or the paired Bluetooth devices follow as rows, up to five, and a list chosen in place holds them all; how
// long "nicht stören" lasts follows its switch. A secured network the system does not know asks for its password in a
// sheet. netz ends with the cable and, while its level stands, a row for each active VPN connection. akku (only with a
// battery) shows the stand, its state and the time left or until full, then the energy profile, which stands in sitzung
// without one, before "sperren" and "sitzung …".
Item {
    id: controls

    // Quickshell's BluetoothAdapterState and BluetoothDeviceState, as this module goes without Quickshell.
    enum AdapterState {
        Disabled = 0,
        Enabled = 1,
        Enabling = 2,
        Disabling = 3,
        Blocked = 4
    }

    enum DeviceState {
        Disconnected = 0,
        Connected = 1,
        Disconnecting = 2,
        Connecting = 3
    }

    // Quickshell's WifiSecurityType and ConnectionFailReason, of which only these values matter here.
    enum Security {
        Owe = 9,
        Open = 10
    }

    enum FailReason {
        NoSecrets = 1,
        WifiClientDisconnected = 2,
        WifiClientFailed = 3,
        WifiAuthTimeout = 4,
        WifiNetworkLost = 5
    }

    // The text of kdeglobals, which names Plasma's pair of light and dark global themes.
    property string kdeglobals
    readonly property bool dark: Prefs.resolvedTheme === "dark"
    readonly property bool doNotDisturb: quiet.on
    // The power profile daemon: whether it runs, its profile (0 power saver, 1 balanced, 2 performance), and whether it
    // offers performance on this machine.
    property bool hasPowerProfiles: false
    property int powerProfile: 1
    property bool hasPerformanceProfile: false
    // The default output and input as PipeWire has them, or null: nodes with a description and their audio's volume
    // (1 for 100%) and muted. The rows set those two on the node itself.
    property var output: null
    property var input: null
    // The devices of each kind to choose from, nodes as above.
    property var outputs: []
    property var inputs: []
    // The programs' streams as PipeWire has them once tracked: id, name, properties (media.class, application.name,
    // application.icon-name, application.process.id, media.name) and audio as above.
    property var streams: []
    // The shell's own process, whose streams are never listed.
    property int ownProcessId: -1
    // The picture of an icon theme's icon by its name, or "" where the theme has none; the host asks its theme.
    property var iconFor: name => ""
    // The streams other programs play, in the order they came.
    readonly property var playing: streams.filter(node => playsAlong(node))
    // Once one stream has an icon, the words of all start at one edge.
    readonly property bool streamIcons: playing.some(node => streamIcon(node) !== "")
    // The ids of the streams the rows show or are about to show.
    property var streamIds: []
    // The displays that can be dimmed, a ListModel of name, title, brightness and max (in powerdevil's units), or null.
    property var displays: null
    // The default Bluetooth adapter as Quickshell has it, or null: its enabled and state.
    property var bluetooth: null
    // Its paired devices: name, connected, state, pairing, batteryAvailable and battery (0 to 1).
    property var bluetoothDevices: []
    // The network as Quickshell's Networking has it, or null without NetworkManager: wifiEnabled and wifiHardwareEnabled.
    property var networking: null
    // Its wireless device (networks with their values, scannerEnabled) and its wired one (connected), or null.
    property var wifiDevice: null
    property var wiredDevice: null
    // Where sheets stand: the host's surface over the panel.
    property Item sheets
    // Where the areas' levels stand: the host's panel below its head, the room this facet fills.
    property Item levels
    // Where the menu of a tile floats: the host's layer over its sheets.
    property Item floats
    // Shows the toast that offers undo after a change (Toaster); null for none.
    property var toaster: null
    // The areas whose tiles are two units wide, as the user's settings list them (PanelTiles), and why they cannot be
    // changed now ("" when they can). The grid shows them with motion while the panel shows, so it follows `shownWide`.
    property var wide: []
    property string wideReason
    property var shownWide: []
    // The area the open size menu is for.
    property string menuArea
    // Where the menu's tile stood as the menu opened; a scroll that moves it closes the menu (rekta.js:3494).
    property point menuTileAt
    readonly property bool bluetoothOn: bluetooth?.enabled ?? false
    readonly property bool wifiOn: networking?.wifiEnabled ?? false
    readonly property bool hasNetwork: wifiDevice !== null || wiredDevice !== null
    readonly property var networkList: wifiDevice?.networks.values ?? []
    readonly property var connectedNetwork: networkList.find(network => network.connected) ?? null
    readonly property bool joining: networkList.some(network => network.stateChanging)
    // The networks by signal while the list shows, kept in that order meanwhile: the signal moves with every scan, and
    // rows that jump under the pointer cannot be pressed. The cause of a failed connection by network name, until the
    // next attempt.
    property var ranked: []
    // By network name, which any network may choose freely: no prototype, so "constructor" is a name like another.
    property var failures: Object.create(null)
    readonly property int inlineNetworkLimit: 5
    readonly property var networksInline: ranked.slice(0, inlineNetworkLimit)
    // The networks show while the level of netz stands with wireless on; the system scans only meanwhile.
    readonly property bool listing: networkLevel.open && wifiOn && wifiDevice !== null
    // The bus NetworkManager is on; a test puts it on a bus of its own.
    property int networkManagerBus: DBusConnection.System
    readonly property int inlineDeviceLimit: 5
    readonly property var devicesInline: connectedFirst(bluetoothDevices).slice(0, inlineDeviceLimit)

    // The display battery: its tile says how it stands and its level the rest.
    property Battery battery: Battery {}
    // The shell's choice among the media players, which the bar's middle shares.
    property PlayerChoice choice: PlayerChoice {}
    // "nicht stören" and how long it lasts, which the bar's middle shows.
    property DoNotDisturb quiet: DoNotDisturb {}
    // The density as the shell has it: auto, comfortable or compact.
    property string density: "auto"
    readonly property list<string> densityWords: ["automatisch", "bequem", "kompakt"]
    // The name the user logs in with, which the tile of the session says.
    property string userName
    // What each area's tile says of it (states.md:319–324): ton the output's name, "stumm" while it is muted, the input's
    // without an output; netz and bluetooth as networkWord() and bluetoothWord() say; "nicht stören" "aus", its end or "an";
    // anzeige the density.
    readonly property string soundWord: output ? (output.audio?.muted ? "stumm" : deviceName(output)) : deviceName(input)
    readonly property string displayWord: `dichte ${densityWords[Math.max(0, densities.indexOf(density))]}`
    readonly property string quietWord: !quiet.on ? "aus" : quiet.endWord || "an"

    // A command for the host to run on the session.
    signal run(var command)
    // An area's tile is to take `columns` units: the host keeps it (a list of names would reach it as a sequence, not an array).
    signal sizeChosen(string area, int columns)
    signal lockAsked
    signal powerProfileChosen(int profile)
    // A device to make the default of its kind.
    signal deviceChosen(var node)
    // A display to set, by name, to a value of its own scale.
    signal brightnessChosen(string name, int value)
    // The session's actions, which the host shows in place of the panel.
    signal sessionAsked
    // A density to keep: auto, comfortable or compact.
    signal densityChosen(string density)
    signal bluetoothChosen(bool on)
    // A Bluetooth device to connect, or to disconnect.
    signal connectionChosen(var device, bool connect)
    // System Settings is to pair a new device: the shell has no BlueZ agent to answer a pairing.
    signal pairingAsked
    signal wifiChosen(bool on)
    // The system is to scan for networks, or to stop: while a list of them shows.
    signal scanWanted(bool on)
    // A network to join that needs nothing more, or to leave.
    signal networkChosen(var network)
    signal disconnectAsked(var network)
    // A secured network joins with the password the sheet asked for.
    signal passwordChosen(var network, string password)

    function columnsOf(area: string): int {
        return PanelTiles.columnsOf(shownWide, area);
    }

    // The tiles whose width changes glide to their new places and sizes (motion.md:151); nothing moves when the same tiles stay
    // wide, and a panel that does not show has no tiles to glide.
    function followWide() {
        if (PanelTiles.same(wide, shownWide))
            return;
        const next = wide;
        tilePresence.change([], areaGrid.shownTiles(), () => shownWide = next, () => [], 0);
    }

    // A tile asks for its menu at `at` in the tile (collections.md:124–129): the sizes, the current one chosen, standing
    // in the panel, turned to stay in it.
    function openSizeMenu(tile: Tile, at: point, area: string) {
        menuArea = area;
        const columns = PanelTiles.columnsOf(wide, area);
        sizeRows().forEach((row, k) => row.checked = PanelTiles.sizes[k].columns === columns);
        sizeMenu.close(false);
        sizeMenu.control = tile;
        sizeMenu.openAt(0);
        // Only an open menu's rows are shown, so the first one it may choose is found once it is open.
        if (sizeMenu.focusedIndex() >= 0)
            sizeMenu.focusAt(Math.max(0, sizeMenu.items().findIndex(item => !item.disabled)));
        const place = Placement.at(tile.mapToItem(floats, at.x, at.y), sizeMenu.measured(), sizeMenu.area);
        sizeMenu.x = place.x;
        sizeMenu.y = place.y;
        sizeMenu.side = place.side;
        menuTileAt = tile.mapToItem(floats, 0, 0);
    }

    function menuTileMoved() {
        const now = sizeMenu.control?.mapToItem(floats, 0, 0) ?? null;
        if (!now || Math.abs(now.x - menuTileAt.x) > Geometry.contextMenuScrollSlop || Math.abs(now.y - menuTileAt.y) > Geometry.contextMenuScrollSlop)
            sizeMenu.close(false);
    }

    function sizeRows(): var {
        return Array.from(sizeMenu.rows).filter(row => row.objectName === "size");
    }

    // A choice writes the list and offers to undo it, which puts the tile back as it was then.
    function chooseSize(item: MenuItem) {
        const size = PanelTiles.sizes[sizeRows().indexOf(item)];
        const area = menuArea;
        const was = PanelTiles.columnsOf(wide, area);
        if (!size || size.columns === was)
            return;
        sizeChosen(area, size.columns);
        const name = PanelTiles.areas.find(each => each.key === area).name;
        toaster?.show(`${name}: ${size.name}`, {
            undo: () => sizeChosen(area, was)
        });
    }

    // The dark button and the switch of "nicht stören" do this; the Start's commands too.
    function setDark(on: bool) {
        run(LookAndFeel.command(on, kdeglobals));
    }

    function setDoNotDisturb(on: bool) {
        if (on)
            quiet.choose("open");
        else
            quiet.stop();
    }

    // On its way to a network, the joined network, the cable, wireless off, else not connected. "aus" speaks of the
    // wireless switch, so it needs a wireless device.
    function networkWord(): string {
        if (joining)
            return "wartet";
        if (connectedNetwork)
            return connectedNetwork.name;
        if (wiredDevice?.connected)
            return "kabel";
        return wifiDevice && !wifiOn ? "aus" : "getrennt";
    }

    // Its radio blocked, off, the one device connected, how many are, else on.
    function bluetoothWord(): string {
        if (bluetooth?.state === Controls.Blocked)
            return "funk gesperrt";
        if (!bluetoothOn)
            return "aus";
        const connected = bluetoothDevices.filter(device => device.connected);
        if (connected.length === 1)
            return connected[0].name;
        return connected.length > 1 ? `${connected.length} verbunden` : "an";
    }

    // So the few that show are the ones in use; each group keeps its order.
    function connectedFirst(devices: var): var {
        return devices.filter(device => device.connected).concat(devices.filter(device => !device.connected));
    }

    function deviceName(node: var): string {
        return node?.description || node?.name || "";
    }

    // Playback of another program that lasts: recording, video, the shell's own and event sounds are left out. An event
    // sound (libcanberra's, the shell's own among them, played by a process of its own) lasts a moment and would only
    // flicker in and out; pavucontrol leaves them out too.
    function playsAlong(node: var): bool {
        const role = (node.properties["media.role"] ?? "").toLowerCase();
        return node.properties["media.class"] === "Stream/Output/Audio"
            && Number(node.properties["application.process.id"]) !== ownProcessId
            && role !== "event" && role !== "notification";
    }

    // The program's icon by the name it gave its stream; none where it gave none or the theme lacks it.
    // ponytail: a program that names no icon shows none; look up its desktop entry by application.process.binary
    // should many do so.
    function streamIcon(node: var): string {
        const name = node.properties["application.icon-name"] ?? "";
        return name === "" ? "" : iconFor(name);
    }

    function streamName(node: var): string {
        const program = node.properties["application.name"] || node.name;
        return [program, node.properties["media.name"]].filter(word => word).join(" · ");
    }

    // The words of each stream by node id. Streams with the same words get their place among them as a last word, in the
    // order they came, so their rows tell apart and a screen reader says which one; a stream alone has none.
    function numberedWords(nodes: var): var {
        const names = nodes.map(node => streamName(node));
        const counted = {};
        const words = {};
        nodes.forEach((node, index) => {
            const name = names[index];
            counted[name] = (counted[name] ?? 0) + 1;
            const shared = names.filter(other => other === name).length > 1;
            words[node.id] = shared ? `${name} · ${counted[name]}` : name;
        });
        return words;
    }

    // What a stream's row shows: the program's icon and "program · what it plays", both as the program writes them
    // (states.md:230–232), and the stream's volume.
    // Read from the list itself: a property derived from it may not have followed yet when the rows are made.
    function streamLook(node: var): var {
        return {
            words: numberedWords(inRowOrder(playing))[node.id],
            icon: streamIcon(node),
            volume: Math.min(1, node.audio.volume),
            muted: node.audio.muted
        };
    }

    // Streams in the order of their rows (those without one yet last), so the numbers follow the rows.
    function inRowOrder(nodes: var): var {
        const place = node => streamIds.includes(node.id) ? streamIds.indexOf(node.id) : streamIds.length;
        return nodes.slice().sort((a, b) => place(a) - place(b));
    }

    function streamRows(): list<Item> {
        return Array.from({ length: streamItems.count }, (_, index) => streamItems.itemAt(index));
    }

    // The rows follow the streams by id: rows that stay keep their item and its focus, new ones are appended in the
    // order they came, so nothing moves under the pointer. They come and go as rows do, and what lies below makes room
    // or closes the gap (motion.md:41).
    // The focus in a row that leaves goes to the next stream row that stays, at the end to the one before, and without
    // any to the control before the rows (collections.md, "Removing entries").
    function keepFocusPast(rows: var, going: var) {
        const at = rows.findIndex(row => going.includes(row) && holds(row, Window.activeFocusItem));
        if (at < 0)
            return;
        const staying = rows.filter(row => !going.includes(row));
        const next = staying.find(row => rows.indexOf(row) > at) ?? staying[staying.length - 1];
        const target = next ? next.nextItemInFocusChain(true) : rows[0].nextItemInFocusChain(false);
        target?.forceActiveFocus(next ? Qt.TabFocusReason : Qt.BacktabFocusReason);
    }

    function holds(row: Item, item: Item): bool {
        for (let at = item; at; at = at.parent) {
            if (at === row)
                return true;
        }
        return false;
    }

    function followStreams() {
        const now = playing.map(node => node.id);
        const ids = streamIds.filter(id => now.includes(id)).concat(now.filter(id => !streamIds.includes(id)));
        if (String(ids) === String(streamIds))
            return;
        streamIds = ids;
        streamPresence.finish();
        const rows = streamRows();
        const going = rows.filter(row => !ids.includes(row.nodeId));
        const coming = ids.filter(id => !rows.some(row => row.nodeId === id));
        // Rows alone: Qt puts the layer of a fading row beside it, and that one is gone before the change is made.
        const staying = Array.from(soundLevel.rows).filter(item => item instanceof PanelRow && !going.includes(item));
        keepFocusPast(rows, going);
        streamPresence.change(going, staying, () => showStreams(ids), () => streamRows().filter(row => coming.includes(row.nodeId)), coming.length);
    }

    function showStreams(ids: var) {
        for (let index = shownStreams.count - 1; index >= 0; index--) {
            if (!ids.includes(shownStreams.get(index).nodeId))
                shownStreams.remove(index);
        }
        const shown = Array.from({ length: shownStreams.count }, (_, index) => shownStreams.get(index).nodeId);
        ids.filter(id => !shown.includes(id)).forEach(id => shownStreams.append({ nodeId: id }));
        soundLevel.layOutNow();
    }

    // On its way between connected and not; a connection that fails takes the device back to where it was.
    function waiting(device: var): bool {
        return device.pairing || device.state === Controls.Connecting || device.state === Controls.Disconnecting;
    }

    // A device connects or disconnects; one on its way has the system's answer to wait for.
    function pressBluetooth(row: MenuItem) {
        if (row instanceof PairItem) {
            pairingAsked();
            return;
        }
        const device = (row as BluetoothDeviceItem)?.device;
        if (device && !waiting(device))
            connectionChosen(device, !device.connected);
    }

    // Networks already listed keep their place and the vanished ones drop out; new ones follow by signal.
    function rank() {
        const kept = ranked.filter(network => networkList.includes(network));
        const fresh = networkList.filter(network => network.name !== "" && !kept.includes(network));
        fresh.sort((a, b) => b.signalStrength - a.signalStrength || a.name.localeCompare(b.name));
        ranked = kept.concat(fresh);
    }

    // Without wireless, or without its device, the list of all networks closes; the scan stops as the rows hide.
    function dropNetworkList() {
        networksLevel.leave();
        keepFocusIn(networkLevel);
    }

    // Rows of a level that hide while one holds the focus, as the switch goes off from elsewhere or the device goes: Qt
    // leaves the focus on the hidden row, or nowhere once the row has gone with its list, so it goes to the level's first
    // control. A row built anew while the level stands leaves it on the panel, which hands it back (SidePanel).
    function keepFocusIn(level: AreaLevel) {
        Qt.callLater(() => {
            const focused = level.Window.activeFocusItem;
            if (level.open && (!focused || level.isMine(focused) && !focused.visible))
                level.focusFirst();
        });
    }

    function needsPassword(network: var): bool {
        return network.security !== Controls.Open && network.security !== Controls.Owe;
    }

    function failureWord(reason: int): string {
        switch (reason) {
        case Controls.NoSecrets:
            return "kein passwort";
        case Controls.WifiClientDisconnected:
            return "verbindung abgebrochen";
        case Controls.WifiClientFailed:
            return "fehlgeschlagen";
        case Controls.WifiAuthTimeout:
            return "zeitüberschreitung";
        case Controls.WifiNetworkLost:
            return "netz verloren";
        default:
            return "unbekannter fehler";
        }
    }

    function failed(network: var, reason: int) {
        failures = Object.assign(Object.create(null), failures, { [network.name]: failureWord(reason) });
    }

    function forgetFailures() {
        failures = Object.create(null);
    }

    function forgetFailure(network: var) {
        const rest = Object.assign(Object.create(null), failures);
        delete rest[network.name];
        failures = rest;
    }

    // Open or known, it joins at once; a secured one the system does not know asks for its password first. One on its
    // way, or already joined, takes no press (leaving is the button in its row).
    function pressNetwork(row: MenuItem) {
        const network = (row as NetworkItem)?.network;
        if (!network || network.connected || network.stateChanging)
            return;
        forgetFailure(network);
        if (network.known || !needsPassword(network))
            networkChosen(network);
        else
            passwordSheet.ask(network, row);
    }

    readonly property AreaLevel openLevel: Array.from(levels?.children ?? []).find(child => (child as AreaLevel)?.open) ?? null
    readonly property list<string> densities: ["auto", "comfortable", "compact"]
    // Where a status word of the app bar leads, by name: "offline" to the level of netz while there is a network device;
    // the battery's level while there is a battery, else the level of the session.
    readonly property var places: ({
            sound: soundLevel,
            connections: hasNetwork ? networkLevel : null,
            doNotDisturb: quietLevel,
            battery: battery.exists ? batteryLevel : sessionLevel
        })

    width: parent ? parent.width : 0
    // The room below the panel's head less the sheet's padding at its foot (rekta.css:1188): what stands above the grid,
    // at least space-m free, then the grid (rekta.css:1217–1218).
    implicitHeight: Math.max((levels?.height ?? 0) - Tokens.spaceL, above.height + Tokens.spaceM + areaGrid.height)
    onPlayingChanged: followStreams()
    onWideChanged: followWide()
    Component.onCompleted: {
        shownWide = wide;
        followStreams();
    }

    ListModel {
        id: shownStreams
    }

    Presence {
        id: streamPresence

        objectName: "streamPresence"
    }

    Presence {
        id: tilePresence

        objectName: "tilePresence"
    }

    // A press outside the menu closes it and goes on to what lies beneath (rekta.js contextMenu(), `outside`).
    MouseArea {
        objectName: "outsideSizeMenu"
        parent: controls.floats
        width: parent?.width ?? 0
        height: parent?.height ?? 0
        z: Tokens.layerFloat - 1
        visible: sizeMenu.open
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            sizeMenu.close(false);
            mouse.accepted = false;
        }
        onWheel: wheel => wheel.accepted = false
    }

    // The sizes a tile may take under their heading, the current one chosen.
    Menu {
        id: sizeMenu

        objectName: "sizeMenu"
        parent: controls.floats
        width: implicitWidth
        height: implicitHeight
        area: Qt.size(parent?.width ?? 0, parent?.height ?? 0)
        onChosen: item => controls.chooseSize(item)
        onOpenChanged: {
            if (!open && activeFocus)
                focus = false;
        }

        MenuLabel {
            text: "größe"
        }

        Repeater {
            model: PanelTiles.sizes

            delegate: MenuItem {
                required property var modelData

                objectName: "size"
                kind: "radio"
                text: modelData.name
                disabledReason: controls.wideReason
            }
        }
    }

    // Follows the menu's tile through its scroller: one that moves it closes the menu, one that leaves it where it was does not.
    Connections {
        target: sizeMenu.open ? Reveal.scrollerOf(sizeMenu.control) : null
        ignoreUnknownSignals: true

        function onContentYChanged() {
            controls.menuTileMoved();
        }
    }

    // The menu goes with its tile, also when the panel goes and its tiles with it.
    Connections {
        target: sizeMenu.control

        function onVisibleChanged() {
            if (!sizeMenu.control.visible)
                sizeMenu.close(false);
        }
    }

    // What stands above the grid, from the top (states.md:338–345).
    Column {
        id: above

        objectName: "above"
        width: parent.width

        NowPlaying {
            objectName: "nowPlaying"
            choice: controls.choice
        }

        // The sliders used most and the states switched most, a section without a heading (layout.md:84–131): space-xl
        // above and below, space-m between its parts.
        Column {
            objectName: "quick"
            width: parent.width
            topPadding: Tokens.spaceXl
            bottomPadding: Tokens.spaceXl
            spacing: Tokens.spaceM

            VolumeRow {
                node: controls.output
                kind: "output"
                name: "ausgang"
                glyph: "speaker"
            }

            Repeater {
                model: controls.displays

                BrightnessRow {}
            }

            // A state that is only on or off has no tile of its own: a toggle button, half the content wide as one of a
            // row of two space-s apart (forms.md:133–148; rekta.css:394).
            ToggleButton {
                id: darkButton

                objectName: "dark"
                width: (parent.width - Tokens.spaceS) / 2
                icon: "theme"
                text: "dunkel"
                onWord: "an"
                offWord: "aus"
                checked: controls.dark
                onToggled: controls.setDark(checked)
            }
        }
    }

    // One tab stop at the foot, inside the sheet's padding (states.md:332–337), two columns of half the content's width.
    TileGrid {
        id: areaGrid

        objectName: "areas"
        y: controls.height - height
        width: parent.width
        placeWidth: width
        viewportHeight: controls.levels?.height ?? 0
        // As low as what its tiles show, one height for all (rekta.css:112–114, `--rk-opener-h: 0`).
        rowSize: shownTiles().reduce((most, tile) => Math.max(most, tile.implicitHeight), 0)
        oneTabStop: true

        AreaTile {
            id: soundTile

            objectName: "soundTile"
            area: "sound"
            visible: controls.output !== null || controls.input !== null
            glyph: "speaker"
            name: "ton"
            stateWord: controls.soundWord
            onActivated: soundLevel.showFromTile()
        }

        AreaTile {
            id: networkTile

            objectName: "networkTile"
            area: "network"
            visible: controls.hasNetwork
            glyph: "wireless"
            name: "netz"
            stateWord: controls.networkWord()
            onActivated: networkLevel.showFromTile()
        }

        AreaTile {
            id: bluetoothTile

            objectName: "bluetoothTile"
            area: "bluetooth"
            visible: controls.bluetooth !== null
            glyph: "bluetooth"
            name: "bluetooth"
            stateWord: controls.bluetoothWord()
            onActivated: bluetoothLevel.showFromTile()
        }

        AreaTile {
            id: quietTile

            objectName: "quietTile"
            area: "doNotDisturb"
            glyph: "bell"
            name: "nicht stören"
            stateWord: controls.quietWord
            onActivated: quietLevel.showFromTile()
        }

        AreaTile {
            id: batteryTile

            objectName: "batteryTile"
            area: "battery"
            visible: controls.battery.exists
            glyph: "battery"
            name: "akku"
            // "knapp" is the product's own word for the state, on the error colour (colour.md:485–487); a new one turns the tile over.
            property bool lowShown: false
            status: lowShown ? "error" : ""
            word: lowShown ? "knapp" : ""
            // The name carries the word; the description would say it twice.
            Accessible.description: ""
            stateWord: controls.battery.tileWord
            Accessible.name: controls.battery.tileName === "" ? name : `${name}, ${controls.battery.tileName}`
            onActivated: batteryLevel.showFromTile()
            Component.onCompleted: lowShown = controls.battery.low

            Connections {
                function onLowChanged() {
                    batteryTile.news("flip", () => batteryTile.lowShown = controls.battery.low);
                }

                target: controls.battery
            }
        }

        // ponytail: `window` stands in for the display until Rekta has an icon for it; take Rekta's once it does.
        AreaTile {
            id: displayTile

            objectName: "displayTile"
            area: "display"
            glyph: "window"
            name: "anzeige"
            stateWord: controls.displayWord
            onActivated: displayLevel.showFromTile()
        }

        AreaTile {
            id: sessionTile

            objectName: "sessionTile"
            area: "session"
            glyph: "user"
            name: "sitzung"
            stateWord: controls.userName
            onActivated: sessionLevel.showFromTile()
        }
    }

    // An opener tile of the grid: as wide as the user chose, with a menu for the choice.
    component AreaTile: OpenerTile {
        id: areaTile

        required property string area

        columns: controls.columnsOf(area)
        // A tile the open level would leave cut off does not show beside it. Its place from the panel's top
        // (the grid's `y` and its own) is read so a tile that moves is asked again.
        opacity: controls.openLevel && areaGrid.y + y >= 0 && controls.openLevel.cuts(areaTile) ? 0 : 1
        hasMenu: true
        onMenuAsked: at => controls.openSizeMenu(areaTile, at, area)
    }

    AreaLevel {
        id: soundLevel

        objectName: "sound"
        parent: controls.levels
        region: controls
        name: "ton"
        tile: soundTile

        DeviceRow {
            node: controls.output
            devices: controls.outputs
            kind: "output"
            name: "ausgang"
        }

        VolumeRow {
            node: controls.output
            kind: "output"
            name: "ausgang"
            glyph: "speaker"
        }

        Repeater {
            id: streamItems

            model: shownStreams

            StreamRow {}
        }

        DeviceRow {
            node: controls.input
            devices: controls.inputs
            kind: "input"
            name: "eingang"
        }

        VolumeRow {
            node: controls.input
            kind: "input"
            name: "eingang"
            glyph: "microphone"
        }
    }

    // The active VPN connections, read while the level of netz stands.
    VpnConnections {
        id: vpn

        objectName: "vpn"
        watching: networkLevel.open
        bus: controls.networkManagerBus
    }

    AreaLevel {
        id: networkLevel

        objectName: "network"
        parent: controls.levels
        region: controls
        name: "netz"
        tile: networkTile
        levels: [
            PanelLevel {
                id: networksLevel

                objectName: "networks"
                name: "netze"
                onActivated: row => controls.pressNetwork(row)

                Repeater {
                    objectName: "allNetworkItems"
                    model: controls.listing ? controls.ranked : []

                    NetworkItem {}
                }
            }
        ]

        // It shows what the system has: a switch it did not take springs back.
        Toggle {
            objectName: "wifiSwitch"
            width: parent.width
            visible: controls.wifiDevice !== null
            label: "wlan"
            onWord: "an"
            offWord: "aus"
            checked: controls.wifiOn
            disabledReason: controls.networking?.wifiHardwareEnabled === false ? "funk gesperrt" : ""
            onToggled: {
                controls.wifiChosen(checked);
                checked = Qt.binding(() => controls.wifiOn);
            }
        }

        ListRows {
            objectName: "networkRows"
            visible: controls.wifiOn && controls.wifiDevice !== null
            onActivated: row => {
                if (row === allNetworksRow)
                    networksLevel.show(allNetworksRow);
                else
                    controls.pressNetwork(row);
            }

            Empty {
                objectName: "noNetworks"
                visible: controls.ranked.length === 0
                width: parent.width
                text: "keine netze gefunden, die suche läuft"
            }

            Repeater {
                objectName: "networkItems"
                model: controls.networksInline

                NetworkItem {}
            }

            MenuItem {
                id: allNetworksRow

                objectName: "allNetworks"
                visible: controls.ranked.length > controls.inlineNetworkLimit
                inset: 0
                text: "alle netze …"
                opensLevel: true
                activeFocusOnTab: true
            }
        }

        StatementRow {
            label: "kabel"
            value: cableState.word
            present: controls.wiredDevice !== null

            StatusTag {
                id: cableState

                objectName: "wiredState"
                Accessible.ignored: true
                status: controls.wiredDevice?.connected ? "info" : ""
                word: controls.wiredDevice?.connected ? "verbunden" : "getrennt"
            }
        }

        Repeater {
            objectName: "vpnRows"
            model: vpn.rows

            PanelRow {
                id: vpnRow

                required property var modelData

                label: `vpn · ${modelData.name}`
                Accessible.role: Accessible.StaticText
                Accessible.name: `vpn, ${modelData.name}, ${vpnState.word}`

                StatusTag {
                    id: vpnState

                    objectName: "vpnState"
                    Accessible.ignored: true
                    status: vpnRow.modelData.waiting ? "warning" : "info"
                    word: vpnRow.modelData.waiting ? "wartet" : "verbunden"
                }
            }
        }
    }

    // ponytail: an area whose device goes while its level stands (an adapter unplugged) keeps the level with its back
    // row, and leaving it puts the focus on the hidden tile; close the level with its tile should that happen in use.
    AreaLevel {
        id: bluetoothLevel

        objectName: "bluetooth"
        parent: controls.levels
        region: controls
        name: "bluetooth"
        tile: bluetoothTile
        levels: [
            PanelLevel {
                id: devicesLevel

                objectName: "bluetoothDevices"
                name: "geräte"
                onActivated: row => controls.pressBluetooth(row)

                Repeater {
                    model: controls.bluetoothDevices

                    BluetoothDeviceItem {}
                }

                PairItem {
                    objectName: "pairDeviceInAll"
                }
            }
        ]

        // It shows what the adapter has: a switch the system did not take springs back.
        Toggle {
            objectName: "bluetoothSwitch"
            width: parent.width
            visible: controls.bluetooth !== null
            label: "bluetooth"
            onWord: "an"
            offWord: "aus"
            checked: controls.bluetoothOn
            disabledReason: controls.bluetooth?.state === Controls.Blocked ? "funk gesperrt" : ""
            onToggled: {
                controls.bluetoothChosen(checked);
                checked = Qt.binding(() => controls.bluetoothOn);
            }
        }

        ListRows {
            objectName: "deviceRows"
            visible: controls.bluetoothOn
            onActivated: row => {
                if (row === allDevicesRow)
                    devicesLevel.show(allDevicesRow);
                else
                    controls.pressBluetooth(row);
            }

            Repeater {
                model: controls.devicesInline

                BluetoothDeviceItem {}
            }

            MenuItem {
                id: allDevicesRow

                objectName: "allDevices"
                visible: controls.bluetoothDevices.length > controls.inlineDeviceLimit
                inset: 0
                text: "alle geräte …"
                opensLevel: true
                activeFocusOnTab: true
            }

            PairItem {
                objectName: "pairDevice"
            }
        }
    }

    // Switching it on lasts until it is switched off; a length switches it on at once with that end.
    AreaLevel {
        id: quietLevel

        objectName: "quiet"
        parent: controls.levels
        region: controls
        name: "nicht stören"
        tile: quietTile

        Toggle {
            objectName: "doNotDisturb"
            width: parent.width
            label: "nicht stören"
            onWord: "an"
            offWord: "aus"
            checked: controls.quiet.on
            onToggled: {
                controls.setDoNotDisturb(checked);
                checked = Qt.binding(() => controls.quiet.on);
            }
        }

        PanelRow {
            id: quietLengthRow

            label: "dauer"

            Segments {
                objectName: "quietLength"
                label: quietLengthRow.label
                options: ["bis aus", "1 stunde", "bis morgen"]
                currentIndex: controls.quiet.chosen
                onActivated: index => {
                    controls.quiet.choose(controls.quiet.choices[index]);
                    currentIndex = Qt.binding(() => controls.quiet.chosen);
                }
            }
        }
    }

    AreaLevel {
        id: batteryLevel

        objectName: "battery"
        parent: controls.levels
        region: controls
        name: "akku"
        tile: batteryTile

        StatementRow {
            label: "stand"
            value: standValue.text

            Body {
                id: standValue

                objectName: "batteryStand"
                text: `${controls.battery.percent} %`
            }
        }

        StatementRow {
            label: "zustand"
            value: stateValue.text
            present: controls.battery.stateWord !== ""

            Body {
                id: stateValue

                objectName: "batteryState"
                text: controls.battery.stateWord
            }
        }

        StatementRow {
            label: "restzeit"
            value: estimateValue.text
            present: controls.battery.estimate !== ""

            Body {
                id: estimateValue

                objectName: "batteryEstimate"
                text: controls.battery.estimate
            }
        }

        ProfileRow {
            segmentsName: "batteryProfile"
            present: controls.hasPowerProfiles
        }
    }

    AreaLevel {
        id: displayLevel

        objectName: "display"
        parent: controls.levels
        region: controls
        name: "anzeige"
        tile: displayTile

        Repeater {
            model: controls.displays

            BrightnessRow {}
        }

        PanelRow {
            id: densityRow

            label: "dichte"

            Segments {
                objectName: "density"
                label: densityRow.label
                options: controls.densityWords
                currentIndex: controls.densities.indexOf(controls.density)
                // The choice ends the binding; it comes back, so a refused write shows what the shell has.
                onActivated: index => {
                    controls.densityChosen(controls.densities[index]);
                    currentIndex = Qt.binding(() => controls.densities.indexOf(controls.density));
                }
            }
        }
    }

    // Without a battery there is no level of akku to hold the energy profile.
    AreaLevel {
        id: sessionLevel

        objectName: "session"
        parent: controls.levels
        region: controls
        name: "sitzung"
        tile: sessionTile

        ProfileRow {
            segmentsName: "powerProfile"
            present: controls.hasPowerProfiles && !controls.battery.exists
        }

        PanelRow {
            Button {
                objectName: "lock"
                text: "sperren"
                onClicked: controls.lockAsked()
            }
        }

        PanelRow {
            Button {
                objectName: "sessionActions"
                text: "sitzung …"
                onClicked: controls.sessionAsked()
            }
        }
    }

    // A choice made here shows at once; a change from elsewhere (System Settings, another tool) shows as it comes.
    // ponytail: a command that fails leaves the choice showing until the system changes next; follow the command's
    // exit once the host reports it.
    Connections {
        target: controls

        function onDarkChanged() {
            darkButton.checked = controls.dark;
        }

        // Out of sight the password sheet goes.
        function onVisibleChanged() {
            if (!controls.visible)
                passwordSheet.close("cancel");
        }

        // Opening starts the list afresh; closing leaves its rows to go with the level.
        function onListingChanged() {
            if (controls.listing) {
                controls.ranked = [];
                controls.forgetFailures();
                controls.rank();
            }
            controls.scanWanted(controls.listing);
        }

        // A network that came or went while the list shows re-ranks it; closed, the rows are dropped with their objects.
        function onNetworkListChanged() {
            if (controls.listing)
                controls.rank();
            else
                controls.ranked = [];
            if (!controls.networkList.includes(passwordSheet.network))
                passwordSheet.close("gone");
        }

        function onWifiOnChanged() {
            if (!controls.wifiOn)
                controls.dropNetworkList();
        }

        function onWifiDeviceChanged() {
            if (!controls.wifiDevice)
                controls.dropNetworkList();
        }

        function onBluetoothOnChanged() {
            if (!controls.bluetoothOn) {
                devicesLevel.leave();
                controls.keepFocusIn(bluetoothLevel);
            }
        }
    }

    // A level that is closed lists no networks; measured, it shows the rows it would stand with, the inline ones and the
    // row to all (AreaLevel.measure()); the list of all stays empty.
    Connections {
        function onMeasuringChanged() {
            if (networkLevel.measuring)
                controls.rank();
            else if (!controls.listing)
                controls.ranked = [];
        }

        target: networkLevel
    }

    PasswordSheet {
        id: passwordSheet

        objectName: "passwordSheet"
        parent: controls.sheets
        anchors.fill: parent
        onSubmitted: (network, password) => controls.passwordChosen(network, password)
    }


    // A row that only states something, read as one: its words, then the value or state it shows.
    component StatementRow: PanelRow {
        required property string value

        Accessible.role: Accessible.StaticText
        Accessible.name: `${label}, ${value}`
    }

    // The energy profile as a choice between the profiles the system offers; it stands in the battery's level, or in the
    // session's group where there is no battery.
    component ProfileRow: PanelRow {
        id: profileRow

        required property string segmentsName

        label: "energieprofil"

        Segments {
            objectName: profileRow.segmentsName
            label: profileRow.label
            options: controls.hasPerformanceProfile ? ["sparen", "ausgewogen", "leistung"] : ["sparen", "ausgewogen"]
            currentIndex: controls.powerProfile
            // The choice ends the binding; it comes back, so the profile the system has shows.
            onActivated: index => {
                controls.powerProfileChosen(index);
                currentIndex = Qt.binding(() => controls.powerProfile);
            }
        }
    }

    // The default device of one kind in a select of the devices of that kind; choosing one asks for it as the default.
    // The select always shows the default PipeWire has, so a change from elsewhere shows at once. Its label stands above
    // it as a field's does, and the select reads it with the chosen device.
    component DeviceRow: PanelRow {
        id: deviceRow

        required property var node
        required property var devices
        // output or input, which names its controls.
        required property string kind
        required property string name

        present: node !== null

        // A field's label above its control, space-xs apart (forms.md:70; rekta.css:428–429).
        Column {
            spacing: Tokens.spaceXs

            FieldLabel {
                objectName: `${deviceRow.kind}DeviceLabel`
                text: deviceRow.name
            }

            Select {
                id: picker

                objectName: `${deviceRow.kind}Device`
                // As wide as the row (rekta.css:430, an input is 100% wide).
                implicitWidth: deviceRow.width
                label: deviceRow.name
                options: deviceRow.devices.map(node => ({ text: controls.deviceName(node), value: node }))
                currentIndex: deviceRow.devices.indexOf(deviceRow.node)
                // The choice it made ends that binding: it comes back, and the new default shows once PipeWire has it.
                onActivated: index => {
                    controls.deviceChosen(deviceRow.devices[index]);
                    currentIndex = Qt.binding(() => deviceRow.devices.indexOf(deviceRow.node));
                }
            }
        }
    }

    // The volume of the default device of one kind, after the icon button that mutes it.
    component VolumeRow: PanelRow {
        id: volumeRow

        required property var node
        required property string kind
        required property string name
        required property string glyph

        present: node !== null

        VolumeControl {
            implicitWidth: volumeRow.width
            node: volumeRow.node
            kind: volumeRow.kind
            name: volumeRow.name
            glyph: volumeRow.glyph
            volume: Math.min(1, volumeRow.node?.audio?.volume ?? 0)
            muted: volumeRow.node?.audio?.muted ?? false
        }
    }

    // Another program's playback stream: its icon and words, and below them a mute button and a volume of its own,
    // which set this stream alone. A row whose stream has ended leaves showing what it last showed.
    component StreamRow: PanelRow {
        id: streamRow

        required property int nodeId
        readonly property var node: controls.playing.find(node => node.id === nodeId) ?? null
        readonly property var look: node ? controls.streamLook(node) : null
        property var seen: ({
                words: "",
                icon: "",
                volume: 0,
                muted: false
            })

        function keep() {
            if (look)
                seen = look;
        }

        objectName: "stream"
        label: seen.words
        icon: seen.icon
        iconSlot: controls.streamIcons
        onLookChanged: keep()
        Component.onCompleted: keep()

        VolumeControl {
            implicitWidth: streamRow.width
            node: streamRow.node
            kind: "stream"
            name: streamRow.seen.words
            glyph: "speaker"
            volume: streamRow.seen.volume
            muted: streamRow.seen.muted
        }
    }

    // A button that mutes, then the volume slider to the end of the line. Muted, the glyph is struck through
    // (shell.md:13–15) and the slider rests, its value saying why (forms.md, "Disabled controls say why"). Both follow
    // the node, so a change from elsewhere shows at once. A node that has gone takes nothing more.
    // ponytail: a volume raised above 100% shows as 100%, and moving the slider brings it back onto the scale; widen the
    // scale once a raised maximum is wanted.
    component VolumeControl: Item {
        id: volumeControl

        required property var node
        // output, input or stream, which names its controls.
        required property string kind
        // What it sets, read with the names of its controls.
        required property string name
        // speaker or microphone; muted, its -muted form.
        required property string glyph
        required property real volume
        required property bool muted
        // What a press does, as the button's tip; its name says what it sets too (forms.md:389–394).
        readonly property string pressWord: muted ? "ton an" : "stumm schalten"

        implicitHeight: Math.max(muteButton.implicitHeight, volumeSlider.implicitHeight)
        // A change from elsewhere (a key, an app) moves the slider, as moving it ends its binding.
        onVolumeChanged: volumeSlider.value = volume

        IconButton {
            id: muteButton

            objectName: `${volumeControl.kind}Mute`
            anchors.verticalCenter: parent.verticalCenter
            icon: volumeControl.muted ? `${volumeControl.glyph}-muted` : volumeControl.glyph
            label: `${volumeControl.name} ${volumeControl.pressWord}`
            tip: volumeControl.pressWord
            onClicked: {
                if (volumeControl.node)
                    volumeControl.node.audio.muted = !volumeControl.muted;
            }
        }

        // The rest of the line, space-m after the button as the value is after the track (rekta.css:569).
        Slider {
            id: volumeSlider

            objectName: `${volumeControl.kind}Volume`
            anchors.verticalCenter: parent.verticalCenter
            x: muteButton.implicitWidth + Tokens.spaceM
            width: parent.width - x
            value: volumeControl.volume
            disabledReason: volumeControl.muted ? "stumm" : ""
            valueText: disabledReason || `${Math.round(value * 100)}%`
            label: `lautstärke ${volumeControl.name}`
            onMoved: {
                if (volumeControl.node)
                    volumeControl.node.audio.volume = value;
            }
        }
    }

    // A display powerdevil can dim, with the same slider as the volume. A change from elsewhere moves it unless the pointer
    // holds it; it then takes what powerdevil last told.
    // ponytail: a step is 1% of the scale, so a display with fewer than 100 steps snaps to the nearest one; take the display's
    // own step as the slider's stepSize if that shows. A slider moved by the keyboard takes every echo, as only the pointer holds it.
    component BrightnessRow: PanelRow {
        id: brightnessRow

        required property string name
        required property string title
        required property real brightness
        required property real max
        readonly property real share: max > 0 ? Math.min(1, brightness / max) : 0

        label: `helligkeit ${title}`
        onShareChanged: {
            if (!brightnessSlider.pressed)
                brightnessSlider.value = share;
        }

        Slider {
            id: brightnessSlider

            objectName: `${brightnessRow.name}Brightness`
            implicitWidth: brightnessRow.width
            value: brightnessRow.share
            valueText: `${Math.round(value * 100)}%`
            label: `helligkeit ${brightnessRow.title}`
            onMoved: controls.brightnessChosen(brightnessRow.name, Math.round(value * brightnessRow.max))
            onPressedChanged: {
                if (!pressed)
                    value = brightnessRow.share;
            }
        }
    }

    // A network: its name, what it is (secured, known) and its signal in percent. A joined one has a quiet button to leave;
    // one that failed to join says why in its row until the next attempt. One on its way says so.
    component NetworkItem: MenuItem {
        id: networkItem

        required property var modelData
        readonly property var network: modelData
        readonly property string cause: controls.failures[network.name] ?? ""
        readonly property bool waits: network.stateChanging
        readonly property string kinds: [network.security !== Controls.Open ? "gesichert" : "", network.known ? "bekannt" : ""].filter(part => part !== "").join(" · ")
        readonly property string strength: `${Math.round(network.signalStrength * 100)}%`

        inset: 0
        text: network.name
        activeFocusOnTab: true
        Accessible.name: [text, cause, waits ? "wartet" : "", network.connected ? "verbunden" : kinds, `signal ${strength}`].filter(part => part !== "").join(", ")

        StatusTag {
            objectName: "failure"
            anchors.verticalCenter: parent.verticalCenter
            visible: networkItem.cause !== "" && !networkItem.waits
            status: "error"
            word: networkItem.cause
        }

        StatusTag {
            objectName: "joining"
            anchors.verticalCenter: parent.verticalCenter
            visible: networkItem.waits
            status: "warning"
            word: "wartet"
        }

        Meta {
            objectName: "kinds"
            anchors.verticalCenter: parent.verticalCenter
            visible: networkItem.kinds !== "" && !networkItem.network.connected && !networkItem.waits && networkItem.cause === ""
            text: networkItem.kinds
        }

        // A number to read as data (typography.md, "Weight and case").
        Meta {
            objectName: "signal"
            anchors.verticalCenter: parent.verticalCenter
            text: networkItem.strength
            font.weight: Tokens.fontWeightMedium
        }

        Button {
            objectName: "leave"
            anchors.verticalCenter: parent.verticalCenter
            visible: networkItem.network.connected
            variant: "quiet"
            text: "trennen"
            Accessible.name: `${networkItem.text} trennen`
            onClicked: controls.disconnectAsked(networkItem.network)
        }

        Connections {
            target: networkItem.network

            function onConnectionFailed(reason: int) {
                controls.failed(networkItem.network, reason);
            }
        }
    }

    // The rows of a list in a level, one under another as a menu's rows, on the panel's ground without room before or
    // after them (`.rk-rows`, rekta.css:83–84): a press on one, or Enter or Space on it, says so in `activated`; a held
    // key acts once.
    component ListRows: Column {
        id: listRows

        signal activated(MenuItem row)

        function press(row: Item) {
            if (row instanceof MenuItem && !(row as MenuItem).disabled)
                activated(row as MenuItem);
        }

        width: parent ? parent.width : 0

        Keys.onPressed: event => {
            if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
                return;
            event.accepted = true;
            if (!event.isAutoRepeat)
                press(Window.activeFocusItem);
        }

        TapHandler {
            // A slow click is still a click.
            longPressThreshold: 0

            onTapped: eventPoint => listRows.press(listRows.childAt(eventPoint.position.x, eventPoint.position.y))
        }
    }

    component PairItem: MenuItem {
        inset: 0
        text: "neues gerät koppeln"
        activeFocusOnTab: true
    }

    // A paired device: its name, its battery where it tells, and its state as a status word of the shell's own, each on
    // one of Rekta's statuses (colour.md, "Status vocabulary"): verbunden is active, wartet waiting, getrennt none.
    // ponytail: a connection that fails shows only the state from before, as Quickshell reports no cause; say why once it
    // does.
    component BluetoothDeviceItem: MenuItem {
        id: deviceItem

        required property var modelData
        readonly property var device: modelData
        readonly property bool waits: controls.waiting(device)
        readonly property string battery: device.batteryAvailable ? `${Math.round(device.battery * 100)}%` : ""

        inset: 0
        text: device.name
        activeFocusOnTab: true
        Accessible.name: [text, stateTag.word, battery !== "" ? `akku ${battery}` : ""].filter(part => part !== "").join(", ")

        // A number to read as data (typography.md, "Weight and case").
        Meta {
            objectName: "battery"
            anchors.verticalCenter: parent.verticalCenter
            visible: deviceItem.battery !== ""
            text: deviceItem.battery
            font.weight: Tokens.fontWeightMedium
        }

        StatusTag {
            id: stateTag

            objectName: "state"
            anchors.verticalCenter: parent.verticalCenter
            status: deviceItem.waits ? "warning" : deviceItem.device.connected ? "info" : ""
            word: deviceItem.waits ? "wartet" : deviceItem.device.connected ? "verbunden" : "getrennt"
        }
    }
}
