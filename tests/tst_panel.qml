pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtTest
import DBusCounterpart
import Notices
import Panel
import Rekta
import Settings
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide
import "RingCut.js" as RingCut

TestCase {
    id: testCase

    name: "Panel"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 720

    // What the panel asked the host to run, and the power profiles chosen in it, oldest first.
    property var commands: []
    property int locksAsked: 0
    property var chosenProfiles: []
    // The lists of wide tiles the panel asked to keep, oldest first, and whether the settings take them.
    property var wideAsked: []
    property bool wideTakes: true
    property var chosenDevices: []
    // The brightness the sliders asked for, as [display, value], oldest first.
    property var brightnessSets: []
    // How often "sitzung …" asked for the session banner.
    property int sessionAsked: 0
    // The Bluetooth switches asked for, whether the adapter takes them, and how often pairing was asked for.
    property var bluetoothSwitches: []
    property bool bluetoothTakes: true
    property int pairingAsked: 0
    // The network switches asked for and whether the system takes them, the scans asked for, the networks joined,
    // the passwords they were joined with and the networks left, oldest first.
    property var wifiSwitches: []
    property bool wifiTakes: true
    property var scans: []
    property var joined: []
    property var passwordsSent: []
    property var leaves: []
    // The keys that no part of the panel took and that reached what lies behind it, oldest first.
    property var keysPast: []
    property Item scene
    // Untyped: qmllint stops without a word on members an Item-typed value lacks.
    property var side
    property var controls
    property NoticeBoard board
    property Toaster toaster
    readonly property easingCurve easeBase: ({ type: Easing.Bezier, bezierCurve: Tokens.easeBase })
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })

    // What lies behind the panel: a place with a title, a line and the control that opened it.
    component Behind: Rectangle {
        color: Tokens.color.bg

        Column {
            x: Tokens.spaceL
            y: Tokens.spaceL
            width: parent.width - 2 * Tokens.spaceL
            spacing: Tokens.spaceM

            Title {
                width: parent.width
                text: "nightly builds"
            }

            Body {
                width: parent.width
                text: "The builds of every branch, run at two each night and kept for thirty days."
            }

            Button {
                objectName: "opener"
                text: "steuerung"
            }
        }
    }

    component ShellPanel: SidePanel {
        id: panel

        property alias controls: controlsFacet

        titles: ["steuerung", "meldungen"]

        Controls {
            id: controlsFacet

            objectName: "controls"
            hasPowerProfiles: true
            onRun: command => testCase.commands = [...testCase.commands, command]
            onLockAsked: testCase.locksAsked++
            onPowerProfileChosen: profile => testCase.chosenProfiles = [...testCase.chosenProfiles, profile]
            onDeviceChosen: node => testCase.chosenDevices = [...testCase.chosenDevices, node]
            onBrightnessChosen: (name, value) => testCase.brightnessSets = [...testCase.brightnessSets, [name, value]]
            onSessionAsked: testCase.sessionAsked += 1
            // As the host and Quickshell have it: the adapter switches at once, a device goes on its way.
            onBluetoothChosen: on => {
                testCase.bluetoothSwitches = [...testCase.bluetoothSwitches, on];
                if (testCase.bluetoothTakes)
                    controlsFacet.bluetooth.enabled = on;
            }
            onConnectionChosen: (device, connect) => connect ? device.connect() : device.disconnect()
            onPairingAsked: testCase.pairingAsked += 1
            sheets: panel.sheets
            levels: panel.levels
            floats: panel.floatLayer
            onSizeChosen: (area, columns) => {
                const list = PanelTiles.sized(controlsFacet.wide, area, columns);
                testCase.wideAsked = [...testCase.wideAsked, list];
                if (testCase.wideTakes)
                    controlsFacet.wide = list;
            }
            // As the host has it, with the networks' own calls.
            onWifiChosen: on => {
                testCase.wifiSwitches = [...testCase.wifiSwitches, on];
                if (testCase.wifiTakes)
                    controlsFacet.networking.wifiEnabled = on;
            }
            onScanWanted: on => testCase.scans = [...testCase.scans, on]
            onNetworkChosen: network => {
                testCase.joined = [...testCase.joined, network.name];
                network.connect();
            }
            onPasswordChosen: (network, password) => {
                testCase.passwordsSent = [...testCase.passwordsSent, password];
                network.connectWithPsk(password);
            }
            onDisconnectAsked: network => {
                testCase.leaves = [...testCase.leaves, network.name];
                network.disconnect();
            }
        }

        Item {
            objectName: "messages"
        }
    }

    FakeNotifications {
        id: fakes
    }

    Component {
        id: sceneComponent

        Item {
            width: 900
            height: 640
            Keys.onPressed: event => testCase.keysPast = [...testCase.keysPast, event.key]

            Behind {
                anchors.fill: parent
            }

            Toaster {
                id: region

                objectName: "toaster"
                width: parent.width
                clock: () => 0
            }

            // As the shell has it: "nicht stören" makes the board quiet.
            NoticeBoard {
                objectName: "board"
                toaster: region
                quiet: scenePanel.controls.doNotDisturb
            }

            ShellPanel {
                id: scenePanel

                objectName: "panel"
                anchors.fill: parent
            }
        }
    }

    // An audio device as PipeWire has it: its description and its audio's volume and muted.
    component FakeDevice: QtObject {
        property string description
        property bool isSink: true
        property QtObject audio: QtObject {
            property real volume: 0.5
            property bool muted: false
        }
    }

    Component {
        id: deviceComponent

        FakeDevice {}
    }

    // A stream's audio as PipeWire has it: volume and muted.
    Component {
        id: audioComponent

        QtObject {
            property real volume: 0.5
            property bool muted: false
        }
    }

    // A Bluetooth adapter as Quickshell has it: enabled and its state.
    component FakeAdapter: QtObject {
        property bool enabled: true
        property int state: Controls.Enabled
    }

    Component {
        id: adapterComponent

        FakeAdapter {}
    }

    // A paired Bluetooth device as Quickshell has it. Like Quickshell's, connect() and disconnect() set the state on its
    // way at once and record the call; the answer is the test's to give.
    component FakeBluetoothDevice: QtObject {
        property string name
        property bool connected: false
        property int state: connected ? Controls.Connected : Controls.Disconnected
        property bool pairing: false
        property bool batteryAvailable: false
        property real battery: 0
        property var calls: []

        function connect() {
            calls = [...calls, "connect"];
            state = Controls.Connecting;
        }

        function disconnect() {
            calls = [...calls, "disconnect"];
            state = Controls.Disconnecting;
        }
    }

    // Quickshell's Networking as the controls read it, and its wireless and wired devices.
    component FakeNetworking: QtObject {
        property bool wifiEnabled: true
        property bool wifiHardwareEnabled: true
    }
    Component {
        id: networkingComponent
        FakeNetworking {}
    }
    component FakeWifiDevice: QtObject {
        property QtObject networks: QtObject {
            property var values: []
        }
    }
    Component {
        id: wifiDeviceComponent
        FakeWifiDevice {}
    }
    component FakeWiredDevice: QtObject {
        property bool connected: true
    }
    Component {
        id: wiredDeviceComponent
        FakeWiredDevice {}
    }
    // A wireless network as Quickshell has it: connect() and disconnect() set stateChanging at once and record the call;
    // the answer, a connection or connectionFailed(), is the test's to give.
    component FakeNetwork: QtObject {
        property string name
        property real signalStrength: 0.5
        property int security: Controls.Open
        property bool known: false
        property bool connected: false
        property bool stateChanging: false
        property var calls: []
        signal connectionFailed(int reason)
        function connect() {
            calls = [...calls, "connect"];
            stateChanging = true;
        }
        function connectWithPsk(psk: string) {
            calls = [...calls, `psk ${psk}`];
            stateChanging = true;
        }
        function disconnect() {
            calls = [...calls, "disconnect"];
            stateChanging = true;
        }
    }
    Component {
        id: networkComponent
        FakeNetwork {}
    }
    // What lies behind the panel, in a colour of its own.
    Component {
        id: behindComponent

        Rectangle {
            anchors.fill: parent
            color: "red"
            z: -1
        }
    }

    // An MPRIS player as Quickshell has it, playing (1 is Playing).
    Component {
        id: playerComponent

        QtObject {
            property string identity: "Elisa"
            property int playbackState: 1
            readonly property bool isPlaying: playbackState === 1
            property string trackTitle: "Teardrop"
            property string trackArtist: "Massive Attack"
            property string trackAlbum: "Mezzanine"
            property string trackArtUrl: ""
            property bool positionSupported: true
            property real position: 134
            property bool lengthSupported: true
            property real length: 243
            property real rate: 1
            property bool canGoPrevious: true
            property bool canGoNext: true
            property bool canTogglePlaying: true
            property bool canPause: true
            property bool canControl: true
            property int toggled: 0

            function togglePlaying() {
                toggled++;
            }
        }
    }

    Component {
        id: bluetoothDeviceComponent

        FakeBluetoothDevice {}
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    // Something behind the panel that scrolls.
    Component {
        id: scrollerBehindComponent

        Flickable {
            anchors.fill: parent
            z: -1
            contentHeight: 5000
        }
    }

    Component {
        id: contactComponent

        // The panel open over a place, as wide as a small window.
        Item {
            width: 760
            height: 640

            Behind {
                anchors.fill: parent
            }

            ShellPanel {
                objectName: "panel"
                anchors.fill: parent
            }
        }
    }

    // Ten panels over a place in two rows of five, one frame of a growing in each.
    Component {
        id: growSheetComponent

        Rectangle {
            width: frames.width + 2 * Tokens.spaceM
            height: frames.height + 2 * Tokens.spaceM
            color: Tokens.color.textContrastLow

            Grid {
                id: frames

                x: Tokens.spaceM
                y: Tokens.spaceM
                columns: 5
                spacing: Tokens.spaceM

                Repeater {
                    model: 10

                    Item {
                        objectName: "frame"
                        width: 520
                        height: 760

                        Behind {
                            anchors.fill: parent
                        }

                        ShellPanel {
                            objectName: "panel"
                            anchors.fill: parent
                        }
                    }
                }
            }
        }
    }

    // Three panels over a place: every tile small, ton wide, and two tiles wide.
    Component {
        id: sizesSheetComponent

        Rectangle {
            width: frames.width + 2 * Tokens.spaceM
            height: frames.height + 2 * Tokens.spaceM
            color: Tokens.color.textContrastLow

            Row {
                id: frames

                objectName: "frames"
                x: Tokens.spaceM
                y: Tokens.spaceM
                spacing: Tokens.spaceM

                Repeater {
                    model: 3

                    Item {
                        required property int index
                        readonly property var wide: [[], ["sound"], ["network", "session"]][index]

                        objectName: "frame"
                        width: 520
                        height: 960

                        Behind {
                            anchors.fill: parent
                        }

                        ShellPanel {
                            objectName: "panel"
                            anchors.fill: parent
                        }
                    }
                }
            }
        }
    }

    function init() {
        KeyboardHand.leads = true;
        KeyboardHand.keyed = false;
        failOnWarning(/TypeError|ReferenceError|Binding loop|Unable to assign \[undefined\]/);
        Prefs.motion = "off";
        commands = [];
        locksAsked = 0;
        chosenProfiles = [];
        wideAsked = [];
        wideTakes = true;
        chosenDevices = [];
        brightnessSets = [];
        sessionAsked = 0;
        bluetoothSwitches = [];
        bluetoothTakes = true;
        pairingAsked = 0;
        wifiSwitches = [];
        wifiTakes = true;
        scans = [];
        joined = [];
        passwordsSent = [];
        leaves = [];
        keysPast = [];
        scene = createTemporaryObject(sceneComponent, testCase);
        side = findChild(scene, "panel");
        controls = side.controls;
        board = findChild(scene, "board");
        toaster = findChild(scene, "toaster");
        controls.toaster = toaster;
        named("opener").forceActiveFocus();
    }

    // The theme, ground and contrast of a contact sheet's colour set.
    function useColours(set: string) {
        Prefs.theme = set === "light" ? "light" : "dark";
        Prefs.ground = set.startsWith("black") ? "black" : "normal";
        Prefs.contrast = set === "black-contrast" ? "more" : "system";
    }

    function cleanup() {
        testCase.height = 720;
        Prefs.ground = "normal";
        Prefs.contrast = "system";
        Tips.hide();
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        Prefs.density = "auto";
    }

    function named(name: string): var {
        return findChild(scene, name);
    }

    function control(name: string): var {
        return findChild(controls, name);
    }

    // The row a control stands in.
    function rowOf(item: var): var {
        let row = item;
        while (row && !(row instanceof PanelRow))
            row = row.parent;
        return row;
    }

    // The hairlines that show inside an item, its own included.
    function hairlinesIn(item: var): var {
        const own = item instanceof Hairline && item.visible ? [item] : [];
        return Array.from(item.children).reduce((lines, child) => lines.concat(hairlinesIn(child)), own);
    }

    // Two outputs and two inputs, the first of each the default, as the host hands them to the controls.
    function giveSound(target: var): var {
        const device = (description, isSink) => createTemporaryObject(deviceComponent, testCase, { description, isSink });
        const sound = {
            speakers: device("Speakers", true),
            headphones: device("Headphones", true),
            microphone: device("Microphone", false),
            headset: device("Headset Microphone", false)
        };
        target.outputs = [sound.speakers, sound.headphones];
        target.inputs = [sound.microphone, sound.headset];
        target.output = sound.speakers;
        target.input = sound.microphone;
        return sound;
    }

    // A program's stream as PipeWire has it once tracked: a playback stream of another process unless `properties`
    // say otherwise.
    function stream(id: int, properties: var, volume: real): var {
        return {
            id,
            name: `node-${id}`,
            properties: Object.assign({
                "media.class": "Stream/Output/Audio",
                "application.process.id": "4242"
            }, properties),
            audio: createTemporaryObject(audioComponent, testCase, { volume })
        };
    }

    // A stream whose properties can change after the controls have it, as Quickshell's node reports them.
    Component {
        id: reportingStreamComponent

        QtObject {
            property int id
            property string name
            property var properties
            property var audio
        }
    }

    function reportingStream(id: int, properties: var): var {
        return createTemporaryObject(reportingStreamComponent, testCase, {
            id,
            name: `node-${id}`,
            properties: Object.assign({
                "media.class": "Stream/Output/Audio",
                "application.process.id": "4242"
            }, properties),
            audio: createTemporaryObject(audioComponent, testCase, { volume: 0.5 })
        });
    }

    // Two tabs of a browser and a music player, as the host hands them to the controls; only the browser names an icon
    // the theme has.
    function giveStreams(target: var): var {
        target.ownProcessId = 1000;
        target.iconFor = name => name === "firefox" ? Qt.resolvedUrl("pictures/blue-32.png").toString() : "";
        const streams = {
            tab: stream(51, { "application.name": "Firefox", "application.icon-name": "firefox", "media.name": "AudioStream" }, 1),
            otherTab: stream(52, { "application.name": "Firefox", "application.icon-name": "firefox", "media.name": "AudioStream" }, 0.4),
            music: stream(53, { "application.name": "Elisa", "application.icon-name": "elisa", "media.name": "Gymnopédie No. 1" }, 0.7)
        };
        target.streams = [streams.tab, streams.otherTab, streams.music];
        return streams;
    }

    function streamRows(): var {
        return shownRows(findChild(controls, "sound")).filter(row => row.objectName === "stream");
    }

    function streamRow(words: string): var {
        return streamRows().find(row => row.label === words) ?? null;
    }

    Component {
        id: displayModelComponent

        ListModel {}
    }

    // A laptop panel at 20% and a monitor at 30%, as the shell's source hands them to the controls.
    function giveDisplays(target: var): var {
        const model = createTemporaryObject(displayModelComponent, testCase);
        model.append({ name: "display0", title: "Built-in Screen", brightness: 51, max: 255 });
        model.append({ name: "display1", title: "Monitor", brightness: 30, max: 100 });
        target.displays = model;
        return model;
    }

    // An adapter that is on and three paired devices: headphones connected with their battery, a speaker and a mouse.
    function giveBluetooth(target: var): var {
        const device = properties => createTemporaryObject(bluetoothDeviceComponent, testCase, properties);
        const bluetooth = {
            adapter: createTemporaryObject(adapterComponent, testCase),
            headphones: device({ name: "Headphones", connected: true, batteryAvailable: true, battery: 0.8 }),
            speaker: device({ name: "Speaker" }),
            mouse: device({ name: "Mouse" })
        };
        target.bluetooth = bluetooth.adapter;
        target.bluetoothDevices = [bluetooth.headphones, bluetooth.speaker, bluetooth.mouse];
        return bluetooth;
    }

    // Paired devices after the three of giveBluetooth, up to `total`; the last is connected.
    function givePairedDevices(target: var, total: int) {
        const more = Array.from({ length: total - 3 }, (_, index) => createTemporaryObject(bluetoothDeviceComponent, testCase, { name: `Device ${index + 4}`, connected: index === total - 4 }));
        target.bluetoothDevices = [...target.bluetoothDevices, ...more];
    }

    // Wireless on, with eight networks in no order: Home (joined, known, secured), Office (known), Guest and Library (open),
    // Neighbour, Cafe, Shop and Hotel (secured, unknown), by falling signal in that order.
    function giveNetworks(target: var): var {
        const network = (name, signalStrength, extra) => createTemporaryObject(networkComponent, testCase, Object.assign({ name, signalStrength, security: 3 }, extra));
        const networks = {
            cafe: network("Cafe", 0.35),
            home: network("Home", 0.9, { connected: true, known: true }),
            office: network("Office", 0.7, { known: true }),
            guest: network("Guest", 0.6, { security: Controls.Open }),
            neighbour: network("Neighbour", 0.5),
            hotel: network("Hotel", 0.2),
            library: network("Library", 0.45, { security: Controls.Open }),
            shop: network("Shop", 0.3)
        };
        const device = createTemporaryObject(wifiDeviceComponent, testCase);
        device.networks.values = Object.values(networks);
        target.networking = createTemporaryObject(networkingComponent, testCase);
        target.wifiDevice = device;
        networks.device = device;
        return networks;
    }
    // The rows that show in a list of the controls: the networks or devices of a level, or a list of all of them chosen
    // in place, its back row first.
    function rowsOf(listName: string): var {
        return Array.from(control(listName).children).filter(row => row instanceof MenuItem && row.visible);
    }
    function typeText(text: string) {
        Array.from(text).forEach(letter => keyClick(letter));
    }
    function sheet(): var {
        return findChild(side, "passwordSheet");
    }

    // What the controls put off with Qt.callLater has run: calls put off later run after it.
    function settleLater() {
        let ran = false;
        Qt.callLater(() => ran = true);
        tryVerify(() => ran);
    }

    // A frame drawn after this point. waitForRendering alone waits for the next frame, which never comes once a scene
    // has nothing left to draw, and then runs out its whole timeout.
    function waitForFrame(item: Item) {
        item.Window.window.update();
        waitForRendering(item);
    }

    // The side panel open on a facet once its slide has ended, so that clicks land where the controls stand.
    function showSettled(index: int) {
        side.show(index);
        tryVerify(() => !findChild(side, "passage").arriving, Tokens.durationModerate * 4, "it has come in");
        waitForFrame(side);
    }

    // The side panel settled on steuerung with an area's level open, as a press on its tile opens it, and drawn.
    function showLevel(name: string): var {
        showSettled(0);
        const level = findChild(controls, name);
        side.reveal(level);
        verify(level.open, name);
        waitForFrame(side);
        return level;
    }

    // A control in the level of an area; the output's mute button and volume stand above the grid too.
    function inLevel(level: string, name: string): var {
        return findChild(findChild(controls, level), name);
    }

    function inSound(name: string): var {
        return inLevel("sound", name);
    }

    // The words a pointer coming to rest on a text brings up, "" for none; coming on from another tip, they show at once.
    function tipOver(text: var): string {
        mouseMove(scene, 1, 1);
        Tips.hiddenAt = Date.now();
        mouseMove(text);
        return Tips.target === text ? Tips.text : "";
    }

    // The option rows of a select's list, in order.
    function optionRows(select: var): var {
        return select.optionRows();
    }

    // A notification arrives as the server hands it over.
    function notify(properties) {
        const fake = fakes.make(properties, []);
        board.arrive(fake);
        return fake;
    }

    function test_the_panel_stands_at_the_trailing_edge_the_full_height_two_and_a_half_tile_units_wide_with_a_sheets_padding() {
        side.show(0);
        const panel = findChild(side, "panel");
        const contentWidth = 2.5 * Tokens.tileUnit + Tokens.spaceS;
        compare(panel.width, 2 * Tokens.spaceM + contentWidth);
        compare(panel.x, 900 - panel.width, "at the trailing edge");
        compare(panel.y, 0);
        compare(panel.height, 640, "the full height");
        const pivot = findChild(side, "pivot");
        compare(pivot.mapToItem(panel, 0, 0).x, Tokens.spaceM, "space-m at the sides");
        compare(pivot.y, Tokens.spaceL, "space-l at the top");
        compare(pivot.width, contentWidth - Tokens.touchTarget, "clear of the close button");
        const facets = findChild(side, "facets");
        compare(facets.mapToItem(panel, 0, 0).x, Tokens.spaceM, "its facets too");
        compare(facets.width, contentWidth);
        const scroller = findChild(side, "scroller");
        compare(scroller.width, panel.width, "they scroll across the ground, so no focus ring at their edge is cut off");
        compare(scroller.y + scroller.height, 640, "down to the bottom edge");
        compare(scroller.contentHeight, facets.height + Tokens.spaceL, "the sheet's padding at its foot scrolls with the facet");
        side.show(1);
        compare(scroller.y + scroller.height, 640, "meldungen too");
        compare(scroller.contentHeight, facets.height + Tokens.spaceL);
        scene.height = 400;
        compare(panel.height, 400);
    }

    function test_the_panel_lies_on_the_ground_with_no_line_along_its_leading_edge() {
        side.show(0);
        const panel = findChild(side, "panel");
        const ground = findChild(side, "ground");
        compare(panel.color, Tokens.color.bg, "the ground alone parts it from the page");
        compare(ground.x, 0);
        compare(ground.width, panel.width);
    }

    function test_nothing_beside_it_is_shaded() {
        side.show(0);
        waitForRendering(scene);
        const image = grabImage(scene);
        verify(Qt.colorEqual(image.pixel(900 - side.panelWidth - 4, 600), Tokens.color.bg), "the place beside it");
        verify(Qt.colorEqual(image.pixel(4, 600), Tokens.color.bg));
    }

    function test_its_pivot_is_a_places_strip_with_no_line_below() {
        side.show(0);
        const pivot = findChild(side, "pivot");
        compare(pivot.level, "nav");
        compare(pivot.titles, ["steuerung", "meldungen"]);
        compare(pivot.placeWidth, 2.5 * Tokens.tileUnit + Tokens.spaceS, "the panel is the place");
        verify(pivot.compact, "and a narrow one, so the strip takes the facet sizes");
        compare(findChild(side, "underPivot"), null);
        compare(findChild(side, "scroller").y, pivot.y + pivot.height, "the facet starts right below it");
    }

    // Its ground is bg, not glass, so an inactive title keeps the pivot colour of Rekta (rekta.css:330).
    function test_on_its_ground_the_pivots_inactive_title_keeps_text_contrast_medium() {
        side.show(0);
        compare(findChild(findChild(findChild(side, "pivot"), "title-1"), "word").color, Tokens.color.textContrastMedium);
    }

    function test_it_slides_all_the_way_in_from_the_trailing_edge_while_a_press_meets_it_where_it_will_stand() {
        Prefs.motion = "on";
        side.show(0);
        const panel = findChild(side, "panel");
        const picture = findChild(side, "picture");
        findChild(side, "passage").pause();
        side.entry = 0;
        compare(picture.x, 900, "it starts wholly beyond the trailing edge");
        side.entry = 0.5;
        compare(picture.x, 900 - panel.width / 2, "it moves whole, never fades or scales");
        compare([picture.y, picture.width, picture.height, picture.opacity], [0, panel.width, panel.height, 1]);
        compare(findChild(side, "whole").sourceItem, panel);
        compare(panel.x, 900 - panel.width, "the panel itself stands at the trailing edge already");
        side.entry = 0;
        mouseClick(findChild(side, "close"));
        verify(findChild(side, "passage").leaving, "so its close button takes a press in the first frame");
    }

    // The bands of the picture that hold something, from the top.
    function bandsShown(): var {
        return Array.from(findChild(side, "picture").children).filter(child => child.objectName === "band" && child.height > 0);
    }

    // The panel called up with its slide and its waves held where they are, all of it standing.
    function holdTheWaves(index: int): var {
        side.show(index);
        const passage = findChild(side, "passage");
        passage.pause();
        side.entry = 1;
        waitForFrame(side);
        const picture = findChild(side, "picture");
        findChild(picture, "waves").pause();
        picture.at = picture.wholeTime;
        const bands = bandsShown();
        waitForFrame(side);
        return bands;
    }

    function letTheWavesEnd(bands: var) {
        findChild(findChild(side, "picture"), "waves").complete();
        findChild(side, "passage").complete();
    }

    function test_called_up_its_parts_rise_in_waves_the_title_first_and_all_from_the_fourth_on_together() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
        const bands = holdTheWaves(0);
        const panel = findChild(side, "panel");
        const topOf = part => part.mapToItem(panel, 0, 0).y - Geometry.focusRingReach;
        const parts = blockParts();
        compare(parts.length, 3, "premise: volume, dunkel and the grid");
        const bounds = [0, ...parts.map(topOf), panel.height];
        compare(bands.length, 4);
        bands.forEach((band, k) => {
            fuzzyCompare(band.y, bounds[k], 1, `band ${k} begins at its part, its focus ring in it`);
            fuzzyCompare(band.y + band.height, bounds[k + 1], 1, `and reaches to the next`);
        });
        verify(bounds[1] > findChild(side, "scroller").y, "the title and the close button in the first");
        letTheWavesEnd(bands);
        giveDisplays(controls);
        waitForFrame(side);
        side.close();
        tryVerify(() => !side.open);
        const more = holdTheWaves(0);
        compare(more.length, 4, "never more than four");
        fuzzyCompare(more[3].y, topOf(blockParts()[2]), 1, "the fourth holds the third part");
        compare(more[3].y + more[3].height, panel.height, "and all below it");
        letTheWavesEnd(more);
    }

    // A level that stands as the panel comes in rises as one part, after what shows above it.
    function test_a_level_the_panel_comes_in_with_rises_as_one_part() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
        side.show(0);
        const level = findChild(controls, "quiet");
        side.reveal(level);
        verify(level.open && findChild(side, "passage").arriving, "premise: it stands while the panel comes in");
        waitForFrame(side);
        const bands = bandsShown();
        const last = bands[bands.length - 1];
        const top = level.mapToItem(findChild(side, "panel"), 0, 0).y;
        fuzzyCompare(last.sourceRect.y, top - Geometry.focusRingReach, 1);
        letTheWavesEnd(bands);
    }

    // motion.md:84–99: a level opened or left meanwhile hands no part to another wave, where it would stand elsewhere at once.
    function test_a_level_opened_from_its_tile_while_the_parts_rise_moves_none_of_them_to_another_wave() {
        giveSound(controls);
        testCase.height = 960;
        scene.height = 900;
        Prefs.motion = "on";
        side.show(0);
        const picture = findChild(side, "picture");
        const tops = picture.tops.join();
        mouseClick(control("soundTile"));
        const level = findChild(controls, "sound");
        tryVerify(() => level.mapToItem(side, 0, 0).y < control("dark").mapToItem(side, 0, 0).y, 1000, "premise: it grows over more than the grid");
        picture.place();
        verify(picture.rising, "premise: the parts still rise");
        compare(picture.tops.join(), tops);
        side.close();
        tryVerify(() => !side.open);
        side.show(0);
        compare(picture.tops.join(), tops, "called up again without it, too");
        findChild(side, "passage").complete();
    }

    function test_a_level_the_panel_came_in_with_and_left_while_it_rises_hands_no_part_to_another_wave() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
        side.show(0);
        const picture = findChild(side, "picture");
        const without = picture.tops.join();
        const level = findChild(controls, "sound");
        side.reveal(level);
        const tops = picture.tops.join();
        verify(tops !== without, "premise: the level rises as one part");
        level.leave();
        picture.place();
        verify(!level.open && picture.rising);
        compare(picture.tops.join(), tops);
        side.close();
        tryVerify(() => !side.open);
        side.show(0);
        compare(picture.tops.join(), without, "called up again without it, its parts rise on their own");
        findChild(side, "passage").complete();
    }

    function test_as_the_facet_scrolls_while_its_parts_rise_the_title_stays_whole_in_the_first_wave() {
        giveSound(controls);
        scene.height = 300;
        Prefs.motion = "on";
        side.show(0);
        const scroller = named("scroller");
        scroller.contentY = 60;
        const picture = findChild(side, "picture");
        picture.place();
        const panel = findChild(side, "panel");
        verify(blockParts()[0].mapToItem(panel, 0, 0).y < scroller.y, "premise: a part has gone beneath the head");
        compare(picture.tops[1], Math.round(scroller.y));
        findChild(side, "passage").complete();
    }

    // How many pixels between two edges of the scene, from top to bottom, are not `color`.
    function pixelsOtherThan(image: var, from: real, to: real, color: color): int {
        let others = 0;
        for (let y = 1; y < scene.height; y += 5) {
            for (let x = Math.ceil(from) + 1; x < to - 1; x += 5)
                others += Qt.colorEqual(image.pixel(x, y), color) ? 0 : 1;
        }
        return others;
    }

    function test_on_its_way_in_the_panel_shows_only_in_its_picture_which_covers_what_lies_behind_it() {
        giveSound(controls);
        scene.height = 620;
        createTemporaryObject(behindComponent, side);
        Prefs.motion = "on";
        const bands = holdTheWaves(0);
        bands.forEach(band => band.opacity = 0);
        side.entry = 0.5;
        waitForFrame(side);
        const image = grabImage(scene);
        const left = side.width - side.panelWidth;
        const edge = side.width - side.panelWidth / 2;
        const beside = pixelsOtherThan(image, left, edge, "red");
        const within = pixelsOtherThan(image, edge, side.width, Tokens.color.bg);
        letTheWavesEnd(bands);
        compare(beside, 0, "the panel itself does not show where it will stand");
        compare(within, 0, "nothing shows through before its parts have come");
    }

    // motion.md:406: arrive-distance over duration-long, whole after duration-short, duration-greet between two waves.
    function test_each_wave_rises_arrive_distance_over_duration_long_and_is_whole_after_duration_short_a_greet_after_the_one_before() {
        giveSound(controls);
        scene.height = 620;
        showSettled(0);
        side.close();
        Prefs.motion = "on";
        const waves = Array.from(findChild(side, "picture").children).filter(child => child.objectName === "band");
        const ticks = Glide.ticks(testCase);
        const since = Date.now();
        const runs = waves.map(band => ({ risen: Glide.record(band, "risen"), opacity: Glide.record(band, "opacity"), places: Glide.record(band, "y") }));
        side.show(0);
        const passage = findChild(side, "passage");
        verify(!waves.some(band => band.risen > 0 || band.opacity > 0), "nothing of them shows in the first frame");
        tryVerify(() => !findChild(side, "picture").visible, Tokens.durationLong * 4);
        compare(waves.length, 4);
        verify(!passage.arriving);
        const after = (wait, duration) => ({ valueForProgress: share => landing.valueForProgress(Math.max(0, share * (wait + duration) - wait) / duration) });
        waves.forEach((band, k) => {
            const wait = k * Tokens.durationGreet;
            for (const [steps, duration] of [[runs[k].risen, Tokens.durationLong], [runs[k].opacity, Tokens.durationShort]]) {
                const stray = Glide.strayOf([{ steps, from: 0, to: 1 }], wait + duration, after(wait, duration), since, ticks);
                verify(stray < 0.03, `wave ${k} over ${duration}: strays ${stray}`);
            }
            const lowest = Math.max(...runs[k].places.map(step => step.value));
            fuzzyCompare(lowest - band.y, Tokens.arriveDistance, 0.5, `wave ${k} rises arrive-distance`);
        });
    }

    function test_the_picture_in_bands_shows_what_it_shows_whole_and_a_band_not_yet_risen_the_same_below_its_place() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
        const bands = holdTheWaves(0);
        const picture = findChild(side, "picture");
        const parts = picture.parts;
        picture.parts = () => [];
        tryVerify(() => bandsShown().length === 1);
        waitForFrame(side);
        const standing = grabImage(side);
        picture.parts = parts;
        tryVerify(() => bandsShown().length === 4);
        waitForFrame(side);
        const left = side.width - side.panelWidth;
        const differing = (image, from, to, lift) => {
            let count = 0;
            for (let y = Math.ceil(from); y < Math.floor(to); y += 2)
                for (let x = left + 1; x < side.width; x += 3)
                    count += Qt.colorEqual(image.pixel(x, y + lift), standing.pixel(x, y)) ? 0 : 1;
            return count;
        };
        const whole = grabImage(side);
        compare(differing(whole, 0, side.height, 0), 0, "no seam and nothing blurred");
        const last = bands[3];
        const from = last.y;
        last.risen = 0.5;
        waitForFrame(side);
        const lifted = grabImage(side);
        compare(differing(lifted, 0, from, 0), 0, "what lies above stands");
        compare(differing(lifted, from, side.height - Tokens.arriveDistance / 2, Tokens.arriveDistance / 2), 0, "the band half its way below its place");
        letTheWavesEnd(bands);
    }

    // The ring on its way stands in the picture the panel shows of itself, so it rises with the part it stands on.
    function test_a_ring_on_its_way_rises_with_the_part_it_stands_on() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
        const bands = holdTheWaves(0);
        const way = ringOnItsWay();
        const left = side.width - side.panelWidth;
        waitForFrame(side);
        const standing = grabImage(side);
        const band = bands[3];
        const from = band.y;
        band.risen = 0.5;
        waitForFrame(side);
        const rising = grabImage(side);
        const lift = Tokens.arriveDistance / 2;
        const at = way.mapToItem(side, way.width / 2, 1);
        verify(at.x > left && at.y > from, "premise: it is on its way in the band");
        fuzzyCompare(standing.pixel(at.x, at.y), Tokens.color.focus, 1);
        fuzzyCompare(rising.pixel(at.x, at.y + lift), Tokens.color.focus, 1, "as far below its place as the part");
        verify(!Qt.colorEqual(rising.pixel(at.x, at.y), Tokens.color.focus), "and none is left at its place");
        keyRelease(Qt.Key_Right);
        letTheWavesEnd(bands);
    }

    // From the first tile of the grid to the next, held half its way.
    function ringOnItsWay(): var {
        control("soundTile").forceActiveFocus();
        keyPress(Qt.Key_Right);
        const way = findChild(side, "traveller");
        verify(way.visible);
        Array.from(way.data).find(child => child instanceof NumberAnimation).pause();
        way.way = 0.5;
        return way;
    }

    function test_a_ring_on_its_way_lands_where_the_tile_stands_after_the_grid_has_grown() {
        giveSound(controls);
        giveBattery(controls);
        testCase.height = 960;
        scene.height = 900;
        Prefs.motion = "on";
        side.show(0);
        findChild(side, "passage").complete();
        const way = ringOnItsWay();
        const ring = way.to;
        const panel = findChild(side, "panel");
        const before = ring.mapToItem(panel, 0, 0).x;
        giveBluetooth(controls);
        waitForFrame(side);
        const now = ring.mapToItem(panel, 0, 0);
        verify(Math.abs(now.x - before) > 10, "premise: its tile stands elsewhere");
        way.way = 1;
        fuzzyCompare(way.x, now.x, 0.01);
        fuzzyCompare(way.y, now.y, 0.01);
        keyRelease(Qt.Key_Right);
    }

    function test_a_press_meets_a_part_where_it_will_stand_before_it_has_risen_data() {
        return [{ tag: "mouse", finger: false }, { tag: "finger", finger: true }];
    }

    function test_a_press_meets_a_part_where_it_will_stand_before_it_has_risen(data) {
        giveSound(controls);
        controls.kdeglobals = "";
        Prefs.motion = "on";
        side.show(0);
        const dark = control("dark");
        compare(dark.mapToItem(scene, dark.width / 2, 0).x, 900 - side.panelWidth / 2, "where it will stand");
        pressAt(dark, dark.width / 2, 2, data.finger);
        compare(commands.length, 1);
        verify(bandsShown().every(band => band.risen < 1), "premise: none has risen yet");
    }

    // motion.md:84–99: the waves keep their clock, whatever way the panel goes meanwhile.
    function test_sent_away_and_called_back_while_its_parts_rise_nothing_jumps() {
        giveSound(controls);
        Prefs.motion = "on";
        side.show(0);
        const bands = Array.from(findChild(side, "picture").children).filter(child => child.objectName === "band");
        const picture = findChild(side, "picture");
        tryVerify(() => bands[1].risen > 0.2, Tokens.durationLong * 2);
        const runs = bands.map(band => Glide.record(band, "risen"));
        const shown = () => [picture.visible, picture.x, ...bands.map(band => band.risen), ...bands.map(band => band.opacity)];
        const standing = shown();
        side.close();
        compare(shown(), standing, "sent away, it goes on from what shows");
        compare(findChild(side, "panel").x, picture.x, "and takes its presses where it shows");
        side.show(0);
        compare(shown(), standing, "called back, too");
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
        for (const steps of runs)
            verify(steps.every((step, k) => k === 0 || step.value >= steps[k - 1].value), "each part only ever rises");
        verify(side.open);
        compare(findChild(side, "whole").sourceItem, null, "all standing, the panel draws itself");
        compare(bands.filter(band => band.sourceItem !== null).length, 0);
    }

    function test_the_parts_rise_on_their_own_only_as_it_is_called_up_from_away_or_let_go_to_open() {
        Prefs.motion = "on";
        const picture = findChild(side, "picture");
        side.drawIn(0.6);
        verify(!picture.rising, "a swipe holds them in the hand");
        side.letGoIn();
        verify(picture.rising && picture.visible, "and let go they rise on");
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
        side.show(1);
        verify(!picture.rising, "a turn to another facet");
        side.close();
        side.show(0);
        verify(!picture.rising, "shown again while it leaves");
        side.close();
        tryVerify(() => !side.open);
        side.show(0);
        verify(picture.rising, "premise: from away they do");
        side.close();
        tryVerify(() => !side.open, Tokens.durationLong * 4);
        verify(!picture.rising && !picture.visible, "gone, nothing runs on");
    }

    // Every wave as it shows: how far it has risen and how whole it is.
    function wavesShown(): var {
        const bands = Array.from(findChild(side, "picture").children).filter(child => child.objectName === "band");
        return bands.map(band => [band.risen, band.opacity]);
    }

    // What the waves show `time` ms into their arrival (motion.md, "Side panel"): a greet apart, each rising over duration-long
    // and whole after duration-short.
    function wavesAt(time: real): var {
        const share = (wave, duration) => landing.valueForProgress(Math.min(1, Math.max(0, (time - wave * Tokens.durationGreet) / duration)));
        return [0, 1, 2, 3].map(wave => [share(wave, Tokens.durationLong), share(wave, Tokens.durationShort)]);
    }

    // Qt's controller takes whole ms, so a wave may stand a step of the curve behind.
    function compareWaves(time: real, context: string) {
        const shown = wavesShown();
        wavesAt(time).forEach((wave, k) => {
            fuzzyCompare(shown[k][0], wave[0], 0.02, `${context}: wave ${k} has risen`);
            fuzzyCompare(shown[k][1], wave[1], 0.02, `${context}: wave ${k} is whole`);
        });
    }

    // 3 × 75 + 600 = 825 ms, from the start of the first wave to the rest of the last (motion.md, "A finger on a surface").
    function readyToDraw() {
        giveSound(controls);
        scene.height = 620;
        Prefs.motion = "on";
    }

    function test_a_finger_drawing_it_in_brings_the_parts_as_far_into_their_arrival_as_the_panel_is_into_its_way() {
        readyToDraw();
        const picture = findChild(side, "picture");
        side.drawIn(1 / 3);
        compareWaves(275, "a third of the way");
        waitForFrame(side);
        compare(bandsShown().length, 4, "each band lies at its part");
        verify(picture.visible && !picture.rising, "they move with the finger alone");
        side.drawIn(2 / 3);
        compareWaves(550, "farther");
        side.drawIn(0.1);
        compareWaves(82.5, "the finger goes back, and so do they");
        side.drawIn(1);
        compareWaves(825, "all the way in");
        verify(!picture.visible, "the parts stand as soon as the panel does");
    }

    function test_a_swipe_going_on_while_a_second_input_lets_go_leaves_no_picture_before_the_resting_panel() {
        readyToDraw();
        const picture = findChild(side, "picture");
        side.drawIn(0.3);
        side.pull(10);
        side.letGo();
        wait(50);
        verify(findChild(side, "passage").arriving && picture.rising, "premise: it still comes in");
        side.drawIn(0.7);
        verify(!picture.rising, "the finger alone moves them again");
        side.letGoIn();
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
    }

    function test_a_finger_resting_on_a_drawn_panel_has_nothing_follow_the_parts_each_frame() {
        readyToDraw();
        const follow = findChild(findChild(side, "picture"), "follow");
        side.show(0);
        verify(follow.running, "premise: parts coming in are followed");
        side.close();
        tryVerify(() => !side.open, Tokens.durationLong * 4);
        side.drawIn(0.3);
        verify(!follow.running);
    }

    function test_a_panel_that_came_to_stand_after_a_catch_keeps_its_parts_at_the_next_pull() {
        readyToDraw();
        const picture = findChild(side, "picture");
        side.drawIn(0.6);
        side.letGoIn();
        wait(40);
        verify(picture.rising, "premise: the finger catches them on their way");
        side.drawOut(0.1);
        side.letGoOut();
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
        side.drawOut(0.7);
        verify(!picture.visible);
    }

    function test_let_go_to_open_the_parts_run_on_in_time_from_what_shows_for_the_share_left() {
        readyToDraw();
        const picture = findChild(side, "picture");
        const waves = findChild(picture, "waves");
        side.drawIn(0.6);
        const standing = wavesShown();
        side.letGoIn();
        compare(wavesShown(), standing, "none jumps and none starts over");
        verify(picture.rising);
        fuzzyCompare(waves.duration, 0.4 * 825, 1);
        compare([waves.from, waves.to], [picture.at, 825]);
        waves.complete();
        compareWaves(825, "all of it");
    }

    function test_let_go_to_close_the_parts_stay_as_they_show_and_leave_with_the_panel() {
        readyToDraw();
        const picture = findChild(side, "picture");
        const passage = findChild(side, "passage");
        side.drawIn(0.3);
        const standing = wavesShown();
        side.letGoIn();
        passage.pause();
        side.entry = 0.1;
        verify(passage.leaving && !picture.rising, "nothing runs on or back");
        verify(picture.visible);
        compare(picture.x, 900 - 0.1 * side.panelWidth, "they leave with the panel");
        compare(wavesShown(), standing);
        passage.resume();
        tryVerify(() => !side.open, Tokens.durationLong * 4);
        verify(!picture.visible);
    }

    function test_called_back_while_it_leaves_with_its_parts_half_there_they_come_in_from_what_shows() {
        readyToDraw();
        const picture = findChild(side, "picture");
        side.drawIn(0.3);
        const standing = wavesShown();
        side.letGoIn();
        side.show(0);
        compare(wavesShown(), standing);
        verify(picture.rising);
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
    }

    function test_a_finger_catching_it_while_its_parts_run_on_takes_them_back_with_it_and_none_jumps_ahead() {
        readyToDraw();
        const picture = findChild(side, "picture");
        const waves = findChild(picture, "waves");
        side.drawIn(0.6);
        side.letGoIn();
        waves.pause();
        picture.at = 500;
        side.drawOut(0.1);
        verify(!waves.running, "the finger has them");
        compareWaves(500, "caught, they stay as they show");
        side.drawOut(0.7);
        compareWaves(0.3 * 825, "drawn back");
        side.drawOut(0.2);
        compareWaves(500, "and on again, no farther than where they were caught");
        side.letGoOut();
        verify(picture.rising, "let go to stay, they run on");
        fuzzyCompare(waves.duration, 825 - 500, 1);
        tryVerify(() => !picture.visible, Tokens.durationLong * 4);
    }

    function test_a_standing_panel_drawn_out_keeps_its_parts_standing() {
        readyToDraw();
        showSettled(0);
        tryVerify(() => !findChild(side, "picture").visible, Tokens.durationLong * 4);
        side.drawOut(0.7);
        verify(!findChild(side, "picture").visible);
        compareWaves(825, "they leave as they do when it is closed");
    }

    function test_under_reduced_motion_the_parts_stand_in_the_panel_that_follows_the_finger() {
        readyToDraw();
        Prefs.motion = "off";
        side.drawIn(0.3);
        verify(!findChild(side, "picture").visible);
        fuzzyCompare(findChild(side, "panel").x, 900 - 0.3 * side.panelWidth, 0.01);
        verify(wavesShown().every(wave => wave[0] === 1 && wave[1] === 1));
        side.letGoIn();
        verify(!findChild(side, "picture").visible);
    }

    function test_it_slides_out_the_way_it_came_over_duration_short_on_ease_out_and_is_closed_once_gone() {
        Prefs.motion = "on";
        const closed = createTemporaryObject(spyComponent, testCase, { target: side, signalName: "closed" });
        showSettled(0);
        const panel = findChild(side, "panel");
        const stray = Glide.strayOnWay(testCase, side, "entry", () => {
            side.close();
            verify(side.open, "it is open while it leaves");
            compare(closed.count, 0);
        }, 0, Tokens.durationShort, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        compare(closed.count, 1);
        verify(!side.open);
        compare(panel.x, 900, "wholly beyond the trailing edge again");
        side.entry = 0.5;
        compare(panel.x, 900 - panel.width / 2, "the panel moves as it goes");
    }

    function test_a_press_sending_it_away_as_it_comes_turns_it_round_where_it_stands() {
        Prefs.motion = "on";
        side.show(0);
        findChild(side, "passage").pause();
        side.entry = 0.6;
        const stray = Glide.strayOnWay(testCase, side, "entry", () => side.close(), 0, 0.6 * Tokens.durationShort, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
    }

    // Whatever turns it round or lets it go midway, it arrives from where it stands, in the share of duration-long left.
    function test_the_panel_arrives_on_ease_landing_from_where_it_stands_data() {
        return [{ tag: "from away", way: "show" }, { tag: "shown again while it leaves", way: "reverse" },
            { tag: "a finger let go before half", way: "finger" }, { tag: "a swipe let go past half", way: "swipe" }];
    }

    function test_the_panel_arrives_on_ease_landing_from_where_it_stands(data) {
        if (data.way !== "show" && data.way !== "swipe")
            showSettled(0);
        Prefs.motion = "on";
        const passage = findChild(side, "passage");
        const ticks = Glide.ticks(testCase);
        let letGo = () => side.show(0);
        if (data.way === "reverse") {
            side.close();
            passage.pause();
            side.entry = 0.5;
        } else if (data.way === "finger") {
            letGo = pullSideways(0.4 * side.panelWidth, true);
        } else if (data.way === "swipe") {
            side.drawIn(0.6);
            letGo = () => side.letGoIn();
        }
        const from = data.way === "show" ? 0 : side.entry;
        const since = Date.now();
        const steps = Glide.record(side, "entry");
        letGo();
        tryVerify(() => !passage.running && side.entry === 1, Tokens.durationModerate * 4, "it has come in");
        const onTheWay = [{ steps, from, to: 1 }];
        const stray = Glide.strayOf(onTheWay, (1 - from) * Tokens.durationLong, landing, since, ticks);
        verify(stray < 0.03, `from ${from}: strays ${stray}`);
        verify(steps.every(step => step.value >= from), "it never jumps back behind where it stood");
    }

    function test_shown_again_while_it_leaves_it_comes_back() {
        Prefs.motion = "on";
        side.show(0);
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        side.close();
        side.show(0);
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        wait(Tokens.durationModerate);
        verify(side.open, "it stays");
    }

    function test_under_reduced_motion_the_panel_stands_at_once_and_goes_at_once() {
        Prefs.motion = "off";
        side.show(0);
        compare(side.entry, 1, "in at once");
        verify(!findChild(side, "picture").visible, "and nothing rises in it");
        compare(findChild(side, "panel").x, 900 - side.panelWidth);
        side.close();
        verify(!side.open, "gone at once, never skipped");
        verify(!side.visible);
    }

    function test_escape_closes_it_and_the_focus_goes_back_to_where_it_was() {
        side.show(0);
        verify(!named("opener").activeFocus, "the panel holds the focus");
        keyClick(Qt.Key_Escape);
        verify(!side.open);
        verify(named("opener").activeFocus, "and gives it back");
    }

    function test_a_quiet_close_button_named_schliessen_stands_space_xs_from_the_top_trailing_corner_clear_of_the_pivot() {
        side.show(0);
        const button = findChild(side, "close");
        const ground = findChild(side, "ground");
        compare(button.parent, ground);
        compare(button.x + button.width, ground.width - Tokens.spaceXs);
        compare(button.y, Tokens.spaceXs);
        compare(button.icon, "close");
        compare(button.variant, "quiet");
        compare(button.Accessible.name, "schließen");
        compare(button.tip, "schließen", "its tip reads its name");
        const pivot = findChild(side, "pivot");
        compare(pivot.x + pivot.width, Tokens.spaceM + side.contentWidth - Tokens.touchTarget, "the pivot keeps a touch target clear");
    }

    function test_the_close_button_sends_it_away_the_way_escape_does_and_the_focus_goes_back() {
        Prefs.motion = "on";
        showSettled(0);
        mouseClick(findChild(side, "close"));
        verify(findChild(side, "passage").leaving, "it leaves the way it came");
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        verify(named("opener").activeFocus, "and gives the focus back");
    }

    function test_tab_reaches_the_close_button_last_and_space_on_it_closes_the_panel() {
        side.show(1);
        const button = findChild(side, "close");
        verify(findChild(side, "pivot").activeFocus, "an empty facet starts at the pivot, not at the button");
        keyClick(Qt.Key_Tab);
        verify(button.activeFocus, "the last stop in meldungen");
        keyClick(Qt.Key_Space);
        verify(!side.open);
        verify(named("opener").activeFocus, "and the focus goes back");
    }

    // A finger, or the mouse, laid on the panel's ground beside its content and moved sideways by dx; gives back the
    // letting go.
    function pullSideways(dx: real, byTouch: bool): var {
        const x = 900 - side.panelWidth + Tokens.spaceM / 2;
        const y = 160;
        const touch = byTouch ? touchEvent(scene) : null;
        if (touch)
            touch.press(0, scene, x, y).commit();
        else
            mousePress(scene, x, y);
        for (let step = 1; step <= 10; ++step) {
            if (touch)
                touch.move(0, scene, x + dx * step / 10, y).commit();
            else
                mouseMove(scene, x + dx * step / 10, y);
        }
        // Qt Quick holds back a touch move that comes before the frame it waits for and hands it over with that frame;
        // asking for one keeps the wait short when the move itself changes nothing to draw.
        scene.Window.window.update();
        waitForRendering(scene);
        return () => touch ? touch.release(0, scene, x + dx, y).commit() : mouseRelease(scene, x + dx, y);
    }

    function test_the_panel_follows_a_finger_towards_the_trailing_edge_and_past_half_its_width_it_goes() {
        side.show(0);
        const panel = findChild(side, "panel");
        const letGo = pullSideways(0.6 * side.panelWidth, true);
        fuzzyCompare(panel.x, 900 - 0.4 * side.panelWidth, 1, "it follows the finger");
        letGo();
        verify(!side.open, "let go past half its width, it goes");
        verify(named("opener").activeFocus, "and gives the focus back");
    }

    function test_a_finger_let_go_before_half_its_width_has_the_panel_come_back() {
        side.show(0);
        pullSideways(0.4 * side.panelWidth, true)();
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        verify(side.open, "it stays");
        verify(control("dark").activeFocus, "with the focus where it was");
    }

    function test_a_finger_moved_towards_the_leading_edge_leaves_the_panel_at_its_place() {
        side.show(0);
        const letGo = pullSideways(-0.4 * side.panelWidth, true);
        compare(side.entry, 1, "it never comes further in than its place");
        compare(findChild(side, "panel").x, 900 - side.panelWidth);
        letGo();
        compare(side.entry, 1);
        verify(side.open);
    }

    function test_a_finger_swipe_over_an_open_sheet_leaves_the_panel_and_the_sheet_where_they_are() {
        giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        verify(sheet().open);
        const letGo = pullSideways(0.6 * side.panelWidth, true);
        compare(side.entry, 1, "the panel does not follow the finger");
        letGo();
        verify(side.open);
        verify(sheet().open);
    }

    function test_a_finger_during_the_leaving_changes_nothing_and_the_panel_ends_gone() {
        Prefs.motion = "on";
        showSettled(0);
        side.close();
        pullSideways(0.2 * side.panelWidth, true)();
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        compare(side.entry, 0, "wholly beyond the trailing edge");
    }

    function test_a_finger_moved_along_a_slider_sets_the_slider_and_leaves_the_panel_open() {
        giveSound(controls);
        showSettled(0);
        const slider = control("outputVolume");
        const from = slider.mapToItem(scene, slider.width * 0.3, slider.height / 2);
        const touch = touchEvent(scene);
        touch.press(0, scene, from.x, from.y).commit();
        for (let step = 1; step <= 10; ++step)
            touch.move(0, scene, from.x + 0.06 * slider.width * step, from.y).commit();
        touch.release(0, scene, from.x + 0.6 * slider.width, from.y).commit();
        verify(controls.output.audio.volume > 0.8, "the slider follows the finger");
        verify(side.open, "the panel stays");
        compare(side.entry, 1);
    }

    function test_in_a_panel_that_scrolls_a_finger_swipe_on_its_ground_still_sends_it_away() {
        giveSound(controls);
        giveBluetooth(controls);
        scene.height = 300;
        side.show(0);
        verify(named("scroller").interactive, "the facet scrolls");
        pullSideways(0.6 * side.panelWidth, true)();
        verify(!side.open);
    }

    function test_a_mouse_drag_towards_the_trailing_edge_leaves_the_panel_where_it_is() {
        side.show(0);
        const letGo = pullSideways(0.8 * side.panelWidth, false);
        compare(side.entry, 1, "it does not follow the mouse");
        letGo();
        verify(side.open);
    }

    function test_a_swipe_from_away_draws_the_panel_in_on_steuerung_and_it_follows_the_swipe() {
        side.show(1);
        side.close();
        const panel = findChild(side, "panel");
        side.drawIn(0.3);
        verify(side.open, "it shows as the swipe comes in");
        compare(side.currentIndex, 0, "on steuerung");
        compare(side.entry, 0.3);
        fuzzyCompare(panel.x, 900 - 0.3 * side.panelWidth, 0.01);
        side.drawIn(0.6);
        fuzzyCompare(panel.x, 900 - 0.6 * side.panelWidth, 0.01, "it follows");
        side.drawIn(0.2);
        fuzzyCompare(panel.x, 900 - 0.2 * side.panelWidth, 0.01, "also back");
        side.drawIn(1.4);
        compare(side.entry, 1, "never further in than its place");
        side.drawIn(-0.3);
        compare(side.entry, 0, "nor further out than the trailing edge");
        verify(side.open, "and it shows until the swipe lets go");
    }

    function test_a_swipe_let_go_at_half_its_width_has_the_panel_come_in_with_the_focus_on_its_first_control() {
        Prefs.motion = "on";
        side.drawIn(0.5);
        side.letGoIn();
        verify(findChild(side, "passage").arriving, "it comes in from where it stands");
        compare(side.entry, 0.5);
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        verify(side.open);
        compare(side.currentIndex, 0);
        verify(control("dark").activeFocus, "the first control holds the focus");
        compare(ringsShowing(control("dark")), 0, "without a ring, as after a pointer");
    }

    function test_a_swipe_let_go_before_half_its_width_has_the_panel_go_and_give_the_focus_back() {
        Prefs.motion = "on";
        const closed = createTemporaryObject(spyComponent, testCase, { target: side, signalName: "closed" });
        side.drawIn(0.49);
        side.letGoIn();
        verify(findChild(side, "passage").leaving, "it goes the way it leaves");
        tryCompare(closed, "count", 1, Tokens.durationModerate * 4);
        verify(!side.open);
        compare(side.entry, 0);
        verify(named("opener").activeFocus, "and the focus goes back");
    }

    function test_a_swipe_that_has_not_come_in_opens_nothing() {
        side.drawIn(0);
        side.drawIn(-0.2);
        verify(!side.open);
        side.letGoIn();
        verify(!side.open);
        verify(named("opener").activeFocus);
    }

    function test_a_swipe_drawing_in_leaves_the_open_panel_where_it_is() {
        side.show(1);
        side.drawIn(0.3);
        compare(side.entry, 1);
        compare(side.currentIndex, 1, "and on its facet");
        side.letGoIn();
        verify(side.open);
        compare(side.entry, 1);
    }

    function test_shown_while_a_swipe_draws_it_in_it_comes_in_and_the_letting_go_changes_nothing() {
        side.drawIn(0.2);
        side.show(0);
        compare(side.entry, 1);
        verify(control("dark").activeFocus);
        side.letGoIn();
        verify(side.open);
        compare(side.entry, 1);
    }

    function test_shown_while_a_swipe_draws_it_in_the_same_swipe_moves_it_no_more() {
        side.drawIn(0.2);
        side.show(0);
        side.drawIn(0.3);
        compare(side.entry, 1, "the swipe moving on leaves it in");
        side.close();
        verify(!side.open);
        side.drawIn(0.5);
        verify(!side.open, "and once it has gone, the same swipe does not bring it back");
        side.letGoIn();
        side.drawIn(0.3);
        verify(side.open, "the next swipe draws it in again");
        compare(side.entry, 0.3);
    }

    function test_closed_while_a_swipe_draws_it_in_the_same_swipe_moving_on_opens_it_no_more() {
        Prefs.motion = "on";
        side.drawIn(0.4);
        side.toggle(0);
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        side.drawIn(0.5);
        verify(!side.open, "the swipe moving on after the close leaves it away");
        side.letGoIn();
        verify(!side.open);
        side.drawIn(0.3);
        verify(side.open, "the next swipe draws it in again");
        compare(side.entry, 0.3);
    }

    function test_under_reduced_motion_a_close_mid_swipe_holds_against_the_swipe_moving_on() {
        side.drawIn(0.4);
        side.close();
        verify(!side.open, "gone at once");
        side.drawIn(0.45);
        verify(!side.open, "the next step of the same swipe leaves it away");
    }

    function test_closed_while_a_swipe_draws_it_out_its_letting_go_brings_it_back_no_more() {
        Prefs.motion = "on";
        showSettled(0);
        side.drawOut(0.3);
        side.close();
        side.letGoOut();
        verify(!findChild(side, "passage").arriving, "the letting go does not bring it back");
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        verify(!findChild(side, "passage").arriving, "nothing draws it after it has gone");
        compare(side.entry, 0);
    }

    function test_a_swipe_drawing_out_while_the_panel_goes_leaves_it_going() {
        Prefs.motion = "on";
        showSettled(0);
        side.close();
        side.drawOut(0.2);
        side.letGoOut();
        verify(!findChild(side, "passage").arriving, "the swipe does not bring it back");
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        verify(!findChild(side, "passage").arriving, "nothing draws it after it has gone");
        compare(side.entry, 0);
    }

    function test_closed_while_a_swipe_draws_it_in_it_goes_and_its_letting_go_brings_it_back_no_more() {
        Prefs.motion = "on";
        side.drawIn(0.8);
        side.toggle(0);
        verify(findChild(side, "passage").leaving, "it goes");
        side.letGoIn();
        verify(!findChild(side, "passage").arriving, "the letting go does not bring it back");
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        side.drawIn(0);
        verify(!side.open, "nor does the swipe, back where it set out");
    }

    function test_a_swipe_drawing_out_follows_and_past_half_its_width_the_panel_goes_and_gives_the_focus_back() {
        side.show(0);
        const panel = findChild(side, "panel");
        side.drawOut(0.3);
        fuzzyCompare(panel.x, 900 - 0.7 * side.panelWidth, 0.01, "it follows towards the trailing edge");
        side.drawOut(0.6);
        fuzzyCompare(panel.x, 900 - 0.4 * side.panelWidth, 0.01);
        side.letGoOut();
        verify(!side.open, "let go past half its width, it goes");
        verify(named("opener").activeFocus, "and gives the focus back");
    }

    function test_a_swipe_drawing_out_let_go_before_half_its_width_has_the_panel_come_back() {
        Prefs.motion = "on";
        showSettled(0);
        side.drawOut(0.4);
        side.letGoOut();
        verify(findChild(side, "passage").arriving, "it comes back");
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        verify(side.open);
        verify(control("dark").activeFocus, "with the focus where it was");
    }

    function test_each_swipe_is_let_go_only_by_its_own_letting_go() {
        side.drawIn(0.3);
        side.drawOut(0.6);
        compare(side.entry, 0.3, "a swipe out leaves the swipe in where it is");
        side.letGoOut();
        verify(side.open, "and so does its letting go");
        compare(side.entry, 0.3);
        side.drawIn(0.8);
        side.letGoIn();
        compare(side.entry, 1);
        side.drawOut(0.3);
        side.letGoIn();
        fuzzyCompare(side.entry, 0.7, 0.0001, "and a swipe in let go the swipe out");
    }

    function test_a_swipe_drawing_out_while_the_panel_is_away_or_over_an_open_sheet_does_nothing() {
        side.drawOut(0.6);
        side.letGoOut();
        verify(!side.open, "away, it stays away");
        compare(side.entry, 1);
        giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        verify(sheet().open);
        side.drawOut(0.6);
        compare(side.entry, 1, "over a sheet the panel keeps still");
        side.letGoOut();
        verify(side.open);
        verify(sheet().open);
    }

    function test_under_reduced_motion_the_panel_follows_a_swipe_and_its_end_stands_at_once() {
        side.drawIn(0.4);
        compare(side.entry, 0.4, "it follows, moved by hand");
        side.drawIn(0.7);
        side.letGoIn();
        compare(side.entry, 1, "in at once");
        side.drawOut(0.3);
        fuzzyCompare(side.entry, 0.7, 0.0001, "it follows out as well");
        side.letGoOut();
        compare(side.entry, 1, "back at once");
        side.drawOut(0.6);
        side.letGoOut();
        verify(!side.open, "gone at once");
        side.drawIn(0.3);
        side.letGoIn();
        verify(!side.open, "a short swipe in goes at once");
        compare(side.entry, 0);
    }

    function test_escape_closes_it_from_every_control() {
        for (const name of ["dark", "quietTile", "sessionTile"]) {
            side.show(0);
            control(name).forceActiveFocus();
            keyClick(Qt.Key_Escape);
            verify(!side.open, name);
        }
    }

    function test_what_lies_beside_it_takes_presses_and_the_wheel_and_the_panel_stays_open() {
        const opener = named("opener");
        const clicked = createTemporaryObject(spyComponent, testCase, { target: opener, signalName: "clicked" });
        const behind = createTemporaryObject(scrollerBehindComponent, scene);
        showSettled(0);
        mouseWheel(scene, 200, 300, 0, -120);
        tryVerify(() => behind.contentY > 0, 1000, "the wheel scrolls what lies beside it");
        mouseClick(opener);
        compare(clicked.count, 1, "a press reaches it");
        verify(side.open, "and leaves the panel open");
    }

    function test_it_shows_a_facet_from_show_until_it_has_gone_and_a_turn_to_another_facet_moves_that() {
        Prefs.motion = "on";
        verify(!side.shows(0) && !side.shows(1), "away, it shows none");
        side.show(0);
        verify(side.shows(0));
        verify(!side.shows(1));
        side.show(1);
        verify(side.shows(1), "turned to the other facet");
        verify(!side.shows(0));
        tryCompare(side, "entry", 1, Tokens.durationModerate * 4);
        side.close();
        verify(side.shows(1), "still while it leaves");
        tryVerify(() => !side.open, Tokens.durationModerate * 4);
        verify(!side.shows(1), "not once it has gone");
    }

    function test_toggle_closes_it_on_the_facet_in_sight_and_turns_to_another() {
        side.toggle(0);
        verify(side.open);
        side.toggle(1);
        verify(side.open, "another facet");
        compare(side.currentIndex, 1);
        side.toggle(1);
        verify(!side.open, "the same facet");
    }

    function test_it_opens_on_the_facet_asked_for_without_sliding_it_in() {
        Prefs.motion = "on";
        side.show(1);
        compare(side.currentIndex, 1);
        verify(findChild(side, "messages").visible);
        verify(!controls.visible);
        compare(findChild(side, "shift").x, 0, "the facet stands");
        compare(findChild(side, "holder").opacity, 1);
    }

    function test_after_it_opened_on_a_facet_the_next_one_still_comes_from_the_trailing_edge_going_forward() {
        Prefs.motion = "on";
        side.show(0);
        side.show(1);
        side.close();
        tryCompare(side, "open", false, Tokens.durationModerate * 4);
        side.show(0);
        side.show(1);
        verify(findChild(side, "shift").x > 0, "forward, from the trailing edge");
    }

    function test_the_switch_of_dunkel_and_the_grid_stand_in_the_facets_scroll_and_the_panel_has_no_edge_of_its_own() {
        showSettled(0);
        const facets = findChild(side, "facets");
        verify(side.within(facets, control("dark")), "the switch of dunkel");
        verify(side.within(facets, control("areas")), "the grid");
        compare(side.edge, undefined, "no holder at the edge");
    }

    function test_on_their_way_in_the_quick_settings_are_cut_off_at_the_ground_and_paint_nothing_over_the_panel_s_edge() {
        Prefs.motion = "on";
        showSettled(1);
        side.show(0);
        // Held at the start of the way, past the ground's edge, at full opacity so that a pixel over the edge shows.
        findChild(side, "enter").stop();
        findChild(side, "shift").x = -Tokens.slideDistance;
        findChild(side, "holder").opacity = 1;
        waitForRendering(scene);
        // Under the pointer the row is tinted, so a pixel of it over the edge shows.
        const quiet = control("dark");
        const tint = findChild(quiet, "tint");
        const at = quiet.mapToItem(scene, quiet.width / 2, quiet.height / 2);
        mouseMove(scene, at.x, at.y);
        tryCompare(tint, "opacity", 1);
        verify(tint.mapToItem(findChild(side, "ground"), 0, 0).x < 0, "the row reaches past the ground");
        const edge = findChild(side, "panel").mapToItem(scene, 0, 0);
        const besideQuiet = quiet.mapToItem(scene, 0, quiet.height / 2);
        verify(Qt.colorEqual(grabImage(scene).pixel(Math.floor(edge.x) - 1, Math.floor(besideQuiet.y)), Tokens.color.bg), "beside the panel what lies behind it, not the row's tint");
    }

    function test_the_focus_ring_of_a_quick_setting_at_the_grounds_padding_is_not_cut_off() {
        showSettled(0);
        const quiet = control("dark");
        quiet.forceActiveFocus(Qt.TabFocusReason);
        waitForRendering(scene);
        const ring = findChild(quiet, "ring");
        verify(ring.visible);
        const leftStroke = ring.mapToItem(scene, Geometry.focusRingWidth / 2, ring.height / 2);
        verify(Qt.colorEqual(grabImage(scene).pixel(Math.floor(leftStroke.x), Math.floor(leftStroke.y)), Tokens.color.focus));
    }

    function test_the_pivot_picks_steuerung_or_meldungen_and_their_facet_shows() {
        side.show(0);
        verify(controls.visible);
        verify(!findChild(side, "messages").visible);
        findChild(side, "pivot").forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(side.currentIndex, 1);
        verify(findChild(side, "messages").visible);
        verify(!controls.visible);
        keyClick(Qt.Key_Left);
        compare(side.currentIndex, 0);
        verify(controls.visible);
    }

    function test_focus_starts_at_the_first_control_and_on_an_empty_facet_at_the_pivot() {
        side.show(0);
        verify(control("dark").activeFocus, "the first control in steuerung");
        side.close();
        side.show(1);
        verify(findChild(side, "pivot").activeFocus, "meldungen has none yet");
    }

    function ringOf(name: string): var {
        return findChild(control(name), "ring");
    }

    function test_opened_by_a_pointer_no_control_shows_a_focus_ring_until_a_key_is_pressed() {
        KeyboardHand.pressed();
        side.show(0);
        verify(control("dark").activeFocus, "the focus is on the first control all the same");
        compare(ringsShowing(control("dark")), 0);
        keyClick(Qt.Key_Tab);
        verify(control("quietTile").activeFocus);
        compare(ringsShowing(control("quietTile")), 1, "the keyboard brings the ring");
    }

    // The focus rings that show inside an item.
    function ringsShowing(item: var): int {
        let count = item instanceof FocusRing && item.visible ? 1 : 0;
        for (const child of item.children)
            count += ringsShowing(child);
        return count;
    }

    // A panel in a window of its own, so the window can be inactive when the panel opens, as a layer-shell surface is.
    Component {
        id: windowedComponent

        Window {
            property alias panel: windowedPanel
            property alias first: firstToggle

            width: 600
            height: 600

            SidePanel {
                id: windowedPanel

                anchors.fill: parent
                titles: ["steuerung"]

                Column {
                    width: parent ? parent.width : 0

                    Toggle {
                        id: firstToggle

                        activeFocusOnTab: true
                    }

                    Toggle {
                        objectName: "second"
                        activeFocusOnTab: true
                    }
                }
            }
        }
    }

    function test_the_activation_of_the_window_after_a_pointer_open_keeps_the_rings_away() {
        const window = createTemporaryObject(windowedComponent, testCase);
        KeyboardHand.pressed();
        window.panel.show(0);
        window.show();
        window.requestActivate();
        tryVerify(() => window.active);
        tryVerify(() => window.first.activeFocus, 2000, "the window's activation hands the focus to the first control");
        compare(ringsShowing(window.contentItem), 0, "the activation is no key");
    }

    function test_a_key_on_the_pivot_after_a_pointer_open_brings_its_ring() {
        KeyboardHand.pressed();
        side.show(1);
        const pivot = findChild(side, "pivot");
        verify(pivot.activeFocus);
        compare(ringsShowing(pivot), 0);
        keyClick(Qt.Key_Right);
        compare(ringsShowing(pivot), 1, "the arrow moved the selection, and the keyboard has a ring");
    }

    function test_space_on_a_toggle_button_after_a_pointer_open_acts_and_brings_no_ring_as_it_moves_nothing() {
        KeyboardHand.pressed();
        side.show(0);
        control("dark").forceActiveFocus();
        compare(ringsShowing(control("dark")), 0);
        keyClick(Qt.Key_Space);
        compare(ringsShowing(control("dark")), 0);
        keyClick(Qt.Key_Tab);
        compare(ringsShowing(side), 1, "the next key moves the focus");
    }

    function test_an_arrow_on_a_slider_after_a_pointer_open_brings_the_ring() {
        giveSound(controls);
        KeyboardHand.pressed();
        side.show(0);
        const slider = control("outputVolume");
        slider.forceActiveFocus();
        compare(ringsShowing(slider), 0);
        keyClick(Qt.Key_Right);
        compare(ringsShowing(slider), 1, "the slider took the key itself, and the keyboard has a ring");
    }

    function test_shift_tab_after_a_pointer_open_brings_the_ring() {
        KeyboardHand.pressed();
        side.show(0);
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(findChild(side, "pivot").activeFocus);
        compare(ringsShowing(findChild(side, "pivot")), 1);
    }

    function test_opened_by_the_keyboard_the_first_control_shows_its_focus_ring() {
        side.show(0);
        compare(ringsShowing(control("dark")), 1);
    }


    Component {
        id: otherWindow

        Window {
            width: 100
            height: 100
            visible: true
        }
    }

    SignalSpy {
        id: focusSpy

        signalName: "activeFocusItemChanged"
    }

    // Another window takes the keyboard and the panel's window gets it back, which hands the focus back to the control.
    function returnTheWindow(focused: Item) {
        const other = createTemporaryObject(otherWindow, testCase);
        other.requestActivate();
        tryVerify(() => other.active, 5000, "the other window is active");
        focusSpy.target = side.Window.window;
        focusSpy.clear();
        side.Window.window.requestActivate();
        tryVerify(() => focusSpy.count > 0 && side.Window.activeFocusItem === focused, 5000, "the window hands the focus back");
    }

    function test_a_window_coming_back_leaves_the_facet_where_it_was_scrolled() {
        giveSound(controls);
        scene.height = 360;
        showSettled(0);
        const scroller = named("scroller");
        control("sessionTile").forceActiveFocus(Qt.TabFocusReason);
        verify(scroller.contentY > 0, "the focus scrolled the facet");
        scroller.contentY = 0;
        returnTheWindow(control("sessionTile"));
        compare(scroller.contentY, 0);
    }

    function test_a_panel_opened_again_on_the_same_first_control_reveals_it_and_a_window_coming_back_then_scrolls_nothing() {
        giveSound(controls);
        scene.height = 360;
        showSettled(0);
        const scroller = named("scroller");
        const first = side.Window.activeFocusItem;
        side.close();
        tryVerify(() => !side.open, 5000, "it has gone");
        scroller.contentY = scroller.contentHeight;
        side.show(0);
        tryVerify(() => side.Window.activeFocusItem === first && !findChild(side, "passage").arriving, 5000);
        verify(shownWhole(first), "the first control is whole in sight");
        const shown = scroller.contentY;
        scroller.contentY = shown + 20;
        returnTheWindow(first);
        compare(scroller.contentY, shown + 20);
    }

    // Whole in sight with its ring, in the facet's scroll or a level's.
    function shownWhole(item: var, scroller = named("scroller")): bool {
        const ring = Geometry.focusRingReach;
        const top = item.mapToItem(scroller, 0, 0).y - ring;
        return side.within(scroller, item) && top >= -0.5 && top + item.height + 2 * ring <= scroller.height + 0.5;
    }

    function test_in_a_short_panel_tab_and_shift_tab_bring_every_stop_whole_into_sight() {
        giveSound(controls);
        giveBluetooth(controls);
        scene.height = 300;
        showSettled(0);
        const names = [];
        let followed = 0;
        for (const modifier of [Qt.NoModifier, Qt.ShiftModifier]) {
            if (modifier === Qt.ShiftModifier) {
                control("soundTile").forceActiveFocus();
                named("scroller").contentY = 0;
            }
            for (let k = 0; k < 40; k++) {
                keyClick(Qt.Key_Tab, modifier);
                const focused = side.Window.activeFocusItem;
                if (!side.holds(focused) || focused === findChild(side, "pivot"))
                    break;
                names.push(focused.objectName);
                followed = Math.max(followed, named("scroller").contentY);
                // The close button stands at the top corner, always in sight.
                verify(focused === findChild(side, "close") || shownWhole(focused), `${focused.objectName} in sight`);
            }
        }
        for (const name of ["outputVolume", "dark", "soundTile"])
            verify(names.includes(name), `Tab reached ${name}`);
        compare(names.slice(names.indexOf("outputVolume"), names.indexOf("soundTile") + 1), ["outputVolume", "dark", "soundTile"], "from the top down, the grid last");
        verify(followed > 0, "the view followed the focus");
    }

    function test_a_focus_that_scrolls_its_control_into_sight_keeps_the_tip_it_brought() {
        giveSound(controls);
        scene.height = 300;
        const scroller = showLevel("sound");
        verify(scroller.interactive, "a level longer than its room");
        const mute = inSound("inputMute");
        verify(!shownWhole(mute, scroller), "below the view");
        mute.forceActiveFocus(Qt.TabFocusReason);
        verify(shownWhole(mute, scroller));
        verify(named("tip").visible, "its tip stays");
        compare(findChild(named("tip"), "words").text, "stumm schalten");
    }

    function test_every_row_works_from_the_keyboard() {
        controls.hasPerformanceProfile = true;
        controls.kdeglobals = "";
        side.show(0);
        verify(control("dark").activeFocus);
        keyClick(Qt.Key_Space);
        compare(commands, [["plasma-apply-lookandfeel", "--apply", "org.kde.breezedark.desktop"]], "dunkel");
        keyClick(Qt.Key_Tab);
        verify(control("quietTile").activeFocus, "the grid, its first tile");
        keyClick(Qt.Key_Return);
        verify(control("doNotDisturb").activeFocus, "nicht stören's level, its switch");
        keyClick(Qt.Key_Space);
        verify(controls.doNotDisturb, "nicht stören");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Right);
        compare(controls.quiet.choice, "hour", "dauer, where the arrows choose");
        keyClick(Qt.Key_Escape);
        verify(control("quietTile").activeFocus, "back on its tile");
        keyClick(Qt.Key_End);
        verify(control("sessionTile").activeFocus);
        keyClick(Qt.Key_Return);
        verify(control("powerProfile").activeFocus, "sitzung's level, its first control");
        keyClick(Qt.Key_Right);
        compare(chosenProfiles, [2], "energieprofil, where the arrows choose");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Return);
        compare(locksAsked, 1, "sperren");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Return);
        compare(sessionAsked, 1, "sitzung …");
    }

    // What a screen reader finds at and under an item, in the tree's order: the role and name of each node.
    function spoken(item: var): var {
        return AccessibleNodes.under(item).map(node => [node.role, node.name]);
    }

    function spokenRow(control: var): var {
        return spoken(rowOf(control));
    }

    // A row of segments: the control says the row's word and the choice, then each option; row and words say nothing.
    function segmentNodes(name: string, options: var): var {
        return [name, ...options].map(word => [Accessible.RadioButton, word]);
    }

    function test_the_cable_row_is_one_node_that_says_kabel_then_whether_it_is_connected() {
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        showLevel("network");
        const cable = rowOf(control("wiredState"));
        compare(spoken(cable), [[Accessible.StaticText, "kabel, verbunden"]]);
        controls.wiredDevice.connected = false;
        compare(spoken(cable), [[Accessible.StaticText, "kabel, getrennt"]]);
    }

    function test_stand_zustand_and_restzeit_are_one_node_each_word_then_value_and_follow_new_values() {
        giveBattery(controls, { percentage: 64, state: 2, timeToEmpty: 12000 });
        showLevel("battery");
        const stand = () => spokenRow(inLevel("battery", "batteryStand"));
        const state = () => spokenRow(inLevel("battery", "batteryState"));
        const estimate = () => spokenRow(inLevel("battery", "batteryEstimate"));
        compare(stand(), [[Accessible.StaticText, "stand, 64 %"]]);
        compare(state(), [[Accessible.StaticText, "zustand, entlädt"]]);
        compare(estimate(), [[Accessible.StaticText, "restzeit, noch 3 h 20 min"]]);
        giveBattery(controls, { percentage: 63, state: 1, timeToFull: 4200 });
        compare(stand(), [[Accessible.StaticText, "stand, 63 %"]]);
        compare(state(), [[Accessible.StaticText, "zustand, lädt"]]);
        compare(estimate(), [[Accessible.StaticText, "restzeit, bis voll 1 h 10 min"]]);
        giveBattery(controls, { state: 0 });
        compare(state(), [], "no state, no row to read");
        compare(estimate(), [], "no estimate, no row to read");
    }

    function test_dauer_says_its_word_alone_and_unchecked_until_a_length_is_chosen() {
        showLevel("quiet");
        const length = control("quietLength");
        const lengths = ["bis aus", "1 stunde", "bis morgen"];
        compare(spokenRow(length), segmentNodes("dauer", lengths));
        verify(!AccessibleNodes.under(length)[0].checked, "nothing chosen");
        length.choose(2);
        compare(spokenRow(length), segmentNodes("dauer bis morgen", lengths));
        verify(AccessibleNodes.under(length)[0].checked);
        controls.quiet.choose("hour");
        compare(spokenRow(length), segmentNodes("dauer 1 stunde", lengths), "a length chosen elsewhere");
        controls.setDoNotDisturb(false);
        compare(spokenRow(length), segmentNodes("dauer", lengths));
        verify(!AccessibleNodes.under(length)[0].checked);
    }

    function test_energieprofil_says_its_word_and_profile_in_sitzung() {
        showLevel("session");
        const profile = control("powerProfile");
        const profiles = ["sparen", "ausgewogen"];
        compare(spokenRow(profile), segmentNodes("energieprofil ausgewogen", profiles));
        profile.choose(0);
        controls.powerProfile = 0;
        compare(spokenRow(profile), segmentNodes("energieprofil sparen", profiles));
    }

    function test_energieprofil_says_its_word_and_profile_in_akku() {
        giveBattery(controls);
        showLevel("battery");
        const profile = inLevel("battery", "batteryProfile");
        const profiles = ["sparen", "ausgewogen"];
        compare(spokenRow(profile), segmentNodes("energieprofil ausgewogen", profiles));
        controls.powerProfile = 0;
        compare(spokenRow(profile), segmentNodes("energieprofil sparen", profiles), "a profile set elsewhere");
    }

    function test_the_rows_with_other_controls_are_read_through_their_controls_alone() {
        giveSound(controls);
        giveStreams(controls);
        giveDisplays(controls);
        showLevel("sound");
        const read = name => spokenRow(inSound(name));
        compare(read("outputDevice"), [[Accessible.ComboBox, "ausgang Speakers"]]);
        compare(read("inputDevice"), [[Accessible.ComboBox, "eingang Microphone"]]);
        compare(spoken(streamRow("Elisa · Gymnopédie No. 1")), [[Accessible.Button, "Elisa · Gymnopédie No. 1 stumm schalten"], [Accessible.Slider, "lautstärke Elisa · Gymnopédie No. 1"]]);
        compare(read("inputVolume"), [[Accessible.Button, "eingang stumm schalten"], [Accessible.Slider, "lautstärke eingang"]]);
        showSettled(0);
        compare(spokenRow(control("outputVolume")), [[Accessible.Button, "ausgang stumm schalten"], [Accessible.Slider, "lautstärke ausgang"]]);
        compare(spokenRow(control("display0Brightness")), [[Accessible.Slider, "helligkeit Built-in Screen"]]);
        showLevel("session");
        compare(spokenRow(control("lock")), [[Accessible.Button, "sperren"]]);
        compare(spokenRow(control("sessionActions")), [[Accessible.Button, "sitzung …"]]);
    }

    function test_dunkel_applies_the_dark_theme_of_plasmas_pair_and_the_light_one_back() {
        controls.kdeglobals = "[General]\nColorScheme=RektaLight\n\n[KDE]\nDefaultDarkLookAndFeel=org.example.night\nDefaultLightLookAndFeel=org.example.day\nLookAndFeelPackage=org.example.day\n";
        showSettled(0);
        verify(!control("dark").checked, "light now");
        mouseClick(control("dark"));
        compare(commands, [["plasma-apply-lookandfeel", "--apply", "org.example.night"]]);
        mouseClick(control("dark"));
        compare(commands[1], ["plasma-apply-lookandfeel", "--apply", "org.example.day"]);
    }

    function test_without_a_pair_in_kdeglobals_dunkel_switches_between_breeze_and_breeze_dark() {
        compare(LookAndFeel.pair(""), { light: "org.kde.breeze.desktop", dark: "org.kde.breezedark.desktop" });
        compare(LookAndFeel.pair("[KDE]\nAnimationDurationFactor=0.5\n").dark, "org.kde.breezedark.desktop");
        compare(LookAndFeel.pair("[KDE][$i]\nDefaultDarkLookAndFeel[$i]=org.example.night\n").dark, "org.example.night", "KConfig flags");
        compare(LookAndFeel.pair("[Icons]\nDefaultDarkLookAndFeel=org.example.night\n").dark, "org.kde.breezedark.desktop", "only [KDE]");
        compare(LookAndFeel.pair("[KDE Action Restrictions]\nDefaultDarkLookAndFeel=org.example.night\n").dark, "org.kde.breezedark.desktop");
        compare(LookAndFeel.pair("[KDE]\nDefaultLightLookAndFeel = org.example.day\n").light, "org.example.day");
    }

    function test_under_dusk_dunkel_shows_its_dark_variant_and_switches_plasmas_scheme() {
        Prefs.theme = "dusk";
        Prefs.systemColorScheme = Qt.ColorScheme.Dark;
        controls.kdeglobals = "";
        showSettled(0);
        verify(control("dark").checked, "dusk's dark variant is dark");
        mouseClick(control("dark"));
        compare(commands, [["plasma-apply-lookandfeel", "--apply", "org.kde.breeze.desktop"]]);
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
        verify(!control("dark").checked, "its light variant is not");
        compare(Tokens.color, Tokens.duskLight);
    }

    function test_dunkel_shows_the_systems_scheme_also_after_a_change_elsewhere() {
        Prefs.theme = "dark";
        const darkScene = createTemporaryObject(sceneComponent, testCase);
        verify(findChild(darkScene, "dark").checked, "dark from the start");
        darkScene.destroy();
        Prefs.theme = "light";
        showSettled(0);
        Prefs.theme = "dark";
        verify(control("dark").checked);
        compare(findChild(control("dark"), "word").text, "an");
        mouseClick(control("dark"));
        verify(!control("dark").checked, "the choice shows at once");
        Prefs.theme = "light";
        Prefs.theme = "dark";
        verify(control("dark").checked, "and the system's next change too");
        Prefs.theme = "light";
        verify(!control("dark").checked);
        compare(findChild(control("dark"), "word").text, "aus");
    }


    function test_the_power_profile_segments_set_the_profile_and_offer_leistung_only_where_the_machine_has_it() {
        side.show(0);
        const segments = control("powerProfile");
        compare(segments.options, ["sparen", "ausgewogen"]);
        compare(segments.currentIndex, 1, "balanced");
        controls.hasPerformanceProfile = true;
        compare(segments.options, ["sparen", "ausgewogen", "leistung"]);
        segments.forceActiveFocus();
        keyClick(Qt.Key_Left);
        compare(chosenProfiles, [0]);
        controls.powerProfile = 2;
        compare(segments.currentIndex, 2, "a profile set elsewhere shows");
    }

    function test_without_the_power_profile_daemon_its_row_is_gone() {
        showLevel("session");
        verify(rowOf(control("powerProfile")).visible);
        controls.hasPowerProfiles = false;
        verify(!rowOf(control("powerProfile")).visible);
        verify(rowOf(control("lock")).visible, "sperren still stands in sitzung");
    }

    // A laptop battery as UPower reports it, with the values `values` over them.
    function giveBattery(target: var, values: var) {
        const battery = target.battery;
        const stand = Object.assign({ present: true, kind: 2, percentage: 64, state: 2, timeToEmpty: 12000, timeToFull: 0, warningLevel: 1 }, values ?? {});
        for (const key of Object.keys(stand))
            battery[key] = stand[key];
    }

    function test_without_a_battery_there_is_no_akku_tile_and_the_energy_profile_stays_in_sitzung() {
        showSettled(0);
        verify(!control("batteryTile").visible, "a desktop has no akku");
        compare(controls.places.battery, findChild(side, "session"));
        showLevel("session");
        verify(rowOf(control("powerProfile")).visible, "the profile stays in sitzung");
    }

    function test_with_a_battery_the_akku_tile_stands_after_nicht_stoeren_and_the_energy_profile_moves_into_its_level() {
        giveBattery(controls);
        showSettled(0);
        const tile = control("batteryTile");
        verify(tile.visible);
        compare(tile.glyph, "battery");
        compare(tile.name, "akku");
        compare(control("areas").shownTiles(), [control("quietTile"), tile, control("sessionTile")]);
        compare(controls.places.battery, findChild(controls, "battery"));
        showLevel("session");
        verify(!rowOf(control("powerProfile")).visible, "no longer in sitzung");
        verify(rowOf(control("lock")).visible, "sperren still stands there");
        const level = showLevel("battery");
        verify(side.within(level, rowOf(findChild(controls, "batteryProfile"))));
        verify(rowOf(findChild(controls, "batteryProfile")).visible);
    }

    function test_the_akku_tile_says_the_stand_whether_it_charges_or_is_full() {
        giveBattery(controls, { percentage: 64, state: 2 });
        showSettled(0);
        compare(stateOf("batteryTile"), "64 %");
        giveBattery(controls, { state: 1 });
        compare(stateOf("batteryTile"), "64 % · lädt");
        giveBattery(controls, { percentage: 100, state: 4 });
        compare(stateOf("batteryTile"), "voll");
        giveBattery(controls, { percentage: 80, state: 5 });
        compare(stateOf("batteryTile"), "80 %", "held at a charge limit");
    }

    function test_the_akku_tile_says_knapp_on_the_error_colour_from_low_on_and_not_before() {
        giveBattery(controls, { percentage: 20, warningLevel: 2 });
        showSettled(0);
        const tile = control("batteryTile");
        compare(tile.status, "");
        compare(tile.word, "");
        giveBattery(controls, { percentage: 9, warningLevel: 3 });
        tryCompare(tile, "status", "error");
        compare(tile.word, "knapp", "the product's word, not Rekta's failed");
        compare(tile.Accessible.name, "akku, 9 %, knapp");
        compare(tile.Accessible.description, "", "the name has the word, so no second reading");
        giveBattery(controls, { percentage: 4, warningLevel: 4 });
        compare(tile.status, "error");
        compare(tile.word, "knapp");
    }

    function test_a_new_knapp_comes_to_the_akku_tile_as_news_that_waits_while_the_tile_is_held() {
        giveBattery(controls, { percentage: 20, warningLevel: 2 });
        showSettled(0);
        const tile = control("batteryTile");
        tile.held = true;
        giveBattery(controls, { percentage: 9, warningLevel: 3 });
        compare(tile.status, "", "news waits for a held tile");
        tile.held = false;
        tryCompare(tile, "status", "error");
    }

    function test_a_new_knapp_moves_what_the_akku_tile_says_and_its_end_does_too() {
        Prefs.motion = "on";
        giveBattery(controls, { percentage: 20, warningLevel: 2 });
        showSettled(0);
        const tile = control("batteryTile");
        const news = findChild(tile, "news");
        giveBattery(controls, { percentage: 9, warningLevel: 3 });
        verify(news.leafing, "a new status is no continuous reading");
        tryCompare(tile, "status", "error", 500);
        tryCompare(news, "peeking", false, 2000);
        giveBattery(controls, { percentage: 30, warningLevel: 1 });
        verify(news.leafing, "a status that goes is news too");
        tryCompare(tile, "status", "", 500);
    }

    // UPower makes its DisplayDevice the UPS whenever one is present, on a laptop too: that is no battery of this machine.
    function test_a_ups_as_the_display_device_has_no_akku_tile_and_keeps_the_energy_profile_in_sitzung() {
        giveBattery(controls, { kind: 3 });
        showSettled(0);
        verify(!control("batteryTile").visible, "a UPS is no akku");
        compare(controls.places.battery, findChild(side, "session"));
        showLevel("session");
        verify(rowOf(control("powerProfile")).visible, "the profile stays reachable in sitzung");
    }

    function test_the_akku_tile_reads_akku_the_stand_and_that_it_charges() {
        giveBattery(controls, { state: 1 });
        showSettled(0);
        compare(control("batteryTile").Accessible.name, "akku, 64 %, lädt");
        giveBattery(controls, { state: 2 });
        compare(control("batteryTile").Accessible.name, "akku, 64 %");
        giveBattery(controls, { percentage: 100, state: 4 });
        compare(control("batteryTile").Accessible.name, "akku, voll");
    }

    function test_the_level_shows_stand_state_time_and_then_the_energy_profile_in_that_order() {
        giveBattery(controls, { percentage: 64, state: 2, timeToEmpty: 12000 });
        showLevel("battery");
        const rows = ["batteryStand", "batteryState", "batteryEstimate", "batteryProfile"].map(name => rowOf(inLevel("battery", name)));
        compare(rows.map(row => row.label), ["stand", "zustand", "restzeit", "energieprofil"]);
        compare(inLevel("battery", "batteryStand").text, "64 %");
        compare(inLevel("battery", "batteryState").text, "entlädt");
        compare(inLevel("battery", "batteryEstimate").text, "noch 3 h 20 min");
        verify(rows.every(row => row.visible));
        for (let k = 1; k < rows.length; k++)
            verify(rows[k].mapToItem(controls, 0, 0).y > rows[k - 1].mapToItem(controls, 0, 0).y, `row ${k} below row ${k - 1}`);
    }

    function test_the_level_says_how_long_until_full_while_charging_and_has_no_time_row_without_an_estimate() {
        giveBattery(controls, { state: 1, timeToFull: 4200 });
        showLevel("battery");
        compare(inLevel("battery", "batteryState").text, "lädt");
        compare(inLevel("battery", "batteryEstimate").text, "bis voll 1 h 10 min");
        giveBattery(controls, { state: 1, timeToFull: 0 });
        verify(!rowOf(inLevel("battery", "batteryEstimate")).visible, "no estimate, no row");
        giveBattery(controls, { state: 4, percentage: 100, timeToFull: 4200 });
        verify(!rowOf(inLevel("battery", "batteryEstimate")).visible, "none once full");
        compare(inLevel("battery", "batteryState").text, "voll");
    }

    function test_the_level_has_no_state_row_while_upower_reports_no_state() {
        giveBattery(controls, { state: 0 });
        showLevel("battery");
        verify(!rowOf(inLevel("battery", "batteryState")).visible);
        compare(inLevel("battery", "batteryStand").text, "64 %");
    }

    function test_the_level_follows_a_battery_that_changes_while_it_stands() {
        giveBattery(controls, { percentage: 64 });
        showLevel("battery");
        giveBattery(controls, { percentage: 63, timeToEmpty: 11400 });
        compare(inLevel("battery", "batteryStand").text, "63 %");
        compare(inLevel("battery", "batteryEstimate").text, "noch 3 h 10 min");
    }

    function test_the_energy_profile_in_the_level_sets_the_profile_and_follows_the_system() {
        giveBattery(controls);
        showLevel("battery");
        const segments = inLevel("battery", "batteryProfile");
        compare(segments.currentIndex, 1);
        segments.forceActiveFocus();
        keyClick(Qt.Key_Left);
        compare(chosenProfiles, [0]);
        compare(segments.currentIndex, 1, "it shows the profile the system has until the system changes it");
        controls.powerProfile = 0;
        compare(segments.currentIndex, 0);
        controls.hasPowerProfiles = false;
        verify(!rowOf(segments).visible, "without the daemon the row is gone");
    }

    function test_a_battery_that_goes_brings_the_energy_profile_back_to_sitzung_and_takes_the_tile() {
        giveBattery(controls);
        showSettled(0);
        controls.battery.present = false;
        verify(!control("batteryTile").visible);
        compare(controls.places.battery, findChild(side, "session"));
        showLevel("session");
        verify(rowOf(control("powerProfile")).visible, "the profile back in sitzung");
    }

    // The level of akku in both themes: charging with an estimate, and low.
    function test_contact_sheet_of_akku_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            for (const look of [["charging", { state: 1, percentage: 64, timeToFull: 4200 }], ["low", { state: 2, percentage: 9, warningLevel: 3, timeToEmpty: 1500 }]]) {
                const contact = createTemporaryObject(contactComponent, testCase);
                contact.height = 800;
                const panel = findChild(contact, "panel");
                giveSound(panel.controls);
                giveDisplays(panel.controls);
                giveBattery(panel.controls, look[1]);
                KeyboardHand.pressed();
                panel.show(0);
                waitForRendering(contact);
                grabImage(contact).save(`panel-battery-tile-sheet-${look[0]}-${theme}.png`);
                findChild(contact, "batteryTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                verify(findChild(contact, "battery").open, `${look[0]} ${theme}`);
                grabImage(contact).save(`panel-battery-sheet-${look[0]}-${theme}.png`);
                contact.destroy();
            }
        }
    }

    // The tiles' sizes, which the user chooses (klein or breit)

    // Every tile of the grid there is: sound, network, bluetooth, the battery and the display, in a window tall enough to show them.
    function giveAllTiles() {
        testCase.height = 960;
        scene.height = 900;
        giveSound(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        giveDisplays(controls);
    }

    // The grid's tiles as "area@column,row", in the grid's order.
    function cells(): var {
        return control("areas").placed.map(cell => `${cell.tile.objectName.replace("Tile", "")}@${cell.column},${cell.row}`);
    }

    function rightClickTile(name: string, x: real, y: real) {
        mouseClick(control(name), x, y, Qt.RightButton);
    }

    function sizeMenu(): var {
        return control("sizeMenu");
    }

    function sizeRow(word: string): var {
        return Array.from(sizeMenu().rows).find(row => row.objectName === "size" && row.text === word);
    }

    function test_without_a_choice_every_tile_is_small_and_two_stand_in_a_row() {
        giveAllTiles();
        showSettled(0);
        compare(cells(), ["sound@0,0", "network@1,0", "bluetooth@0,1", "quiet@1,1", "battery@0,2", "session@1,2"]);
        const grid = control("areas");
        for (const cell of grid.placed)
            compare(cell.tile.width, grid.cellWidth, cell.tile.objectName);
    }

    function test_a_wide_tile_takes_the_whole_width_and_the_rest_follow_in_pairs() {
        giveAllTiles();
        controls.wide = ["sound"];
        showSettled(0);
        compare(cells(), ["sound@0,0", "network@0,1", "bluetooth@1,1", "quiet@0,2", "battery@1,2", "session@0,3"]);
        compare(control("soundTile").width, control("areas").width);
        compare(control("networkTile").width, control("areas").cellWidth);
    }

    function test_a_small_tile_after_a_wide_one_fills_the_hole_beside_the_tile_before_it() {
        giveAllTiles();
        controls.wide = ["network"];
        showSettled(0);
        compare(cells(), ["sound@0,0", "network@0,1", "bluetooth@1,0", "quiet@0,2", "battery@1,2", "session@0,3"]);
    }

    function test_two_wide_tiles_leave_no_hole_that_a_later_small_one_could_fill() {
        giveAllTiles();
        controls.wide = ["sound", "bluetooth"];
        showSettled(0);
        compare(cells(), ["sound@0,0", "network@0,1", "bluetooth@0,2", "quiet@1,1", "battery@0,3", "session@1,3"]);
    }

    function test_each_key_makes_its_own_tile_wide_and_no_other_data() {
        return ["sound", "network", "bluetooth", "doNotDisturb", "battery", "session"].map(area => ({ tag: area, area: area }));
    }

    function test_each_key_makes_its_own_tile_wide_and_no_other(data) {
        giveAllTiles();
        controls.wide = [data.area];
        showSettled(0);
        const tiles = control("areas").shownTiles();
        compare(tiles.length, 6);
        compare(tiles.filter(tile => tile.columns === 2).length, 1);
        compare(PanelTiles.areas.map(area => area.key).indexOf(data.area), tiles.findIndex(tile => tile.columns === 2));
    }

    function test_a_tile_that_is_missing_takes_no_room_whatever_its_size() {
        giveSound(controls);
        controls.wide = ["network", "battery"];
        showSettled(0);
        compare(cells(), ["sound@0,0", "quiet@1,0", "session@0,1"]);
    }

    function test_names_that_are_no_area_and_a_value_that_is_no_list_make_no_tile_wide() {
        giveAllTiles();
        showSettled(0);
        for (const wrong of [["sunset"], "sound", null, { sound: true }]) {
            controls.wide = wrong;
            compare(control("soundTile").columns, 1, JSON.stringify(wrong));
        }
    }

    function test_the_new_sizes_flow_over_duration_moderate_and_ease_base_while_the_panel_shows_and_end_exact() {
        giveAllTiles();
        // sitzung wide keeps the grid at four rows through the change.
        controls.wide = ["session"];
        showSettled(0);
        Prefs.motion = "on";
        const presence = findChild(controls, "tilePresence");
        const sound = control("soundTile");
        const network = control("networkTile");
        const grid = control("areas");
        controls.wide = ["session", "sound"];
        const growing = presence.moving.find(motion => motion.item === sound);
        verify(growing, "the tile that grows is scaled from its old size");
        fuzzyCompare(growing.from.sx, grid.cellWidth / grid.width, 1e-6);
        compare(growing.duration, Tokens.durationModerate);
        compare(growing.curve, Tokens.easeBase);
        compare(sound.contentOpacity, 0, "its words wait until resizeContentFrom");
        const gliding = presence.moving.find(motion => motion.item === network);
        verify(gliding, "the tile that makes room glides");
        fuzzyCompare(gliding.from.x, grid.cellWidth + Tokens.spaceS, 1e-3, "from its old column");
        fuzzyCompare(gliding.from.y, -(grid.rowSize + Tokens.spaceS), 1e-3, "and its old row");
        compare(gliding.duration, Tokens.durationModerate);
        compare(gliding.curve, Tokens.easeBase);
        tryVerify(() => !presence.running, Tokens.durationModerate * 4);
        compare(sound.width, grid.width);
        compare(sound.contentOpacity, 1);
        compare(network.x, 0);
        compare(network.y, sound.height + Tokens.spaceS);
    }

    function test_a_row_more_in_the_grid_moves_what_stands_above_it_along_with_the_tiles() {
        giveAllTiles();
        showSettled(0);
        Prefs.motion = "on";
        const above = control("above");
        const before = above.mapToItem(scene, 0, 0).y;
        const rows = control("areas").height;
        controls.wide = ["sound", "network"];
        const grown = control("areas").height - rows;
        verify(grown > 0, "premise: the grid has grown");
        fuzzyCompare(above.mapToItem(scene, 0, 0).y, before, 0.01, "it starts where it stood");
        const presence = findChild(controls, "tilePresence");
        tryVerify(() => !presence.running, Tokens.durationModerate * 4);
        fuzzyCompare(above.mapToItem(scene, 0, 0).y, before - grown, 0.01, "and has made room");
    }

    function test_a_new_size_stands_at_once_while_the_panel_is_away_and_under_reduced_motion() {
        giveAllTiles();
        Prefs.motion = "on";
        const presence = findChild(controls, "tilePresence");
        controls.wide = ["sound"];
        compare(control("soundTile").columns, 2, "away");
        compare(presence.moving.length, 0);
        showSettled(0);
        Prefs.motion = "off";
        controls.wide = ["network"];
        compare(control("networkTile").width, control("areas").width, "reduced motion");
        compare(control("soundTile").width, control("areas").cellWidth);
        verify(!presence.running);
        compare(control("soundTile").contentOpacity, 1);
    }

    function test_a_list_that_makes_the_same_tiles_wide_neither_moves_anything_nor_restarts_a_flow_that_runs() {
        giveAllTiles();
        controls.wide = ["sound"];
        showSettled(0);
        Prefs.motion = "on";
        const presence = findChild(controls, "tilePresence");
        controls.wide = ["sound", "sunset"];
        verify(!presence.running);
        controls.wide = ["network"];
        const flow = presence.moving.slice();
        verify(flow.length > 0);
        controls.wide = ["network", "sunset"];
        compare(presence.moving, flow, "the flow goes on where it is");
        controls.wide = ["network"];
        compare(presence.moving, flow);
        tryVerify(() => !presence.running, Tokens.durationModerate * 4);
    }

    function test_each_gesture_that_asks_for_the_menu_opens_it_and_none_opens_the_level() {
        giveAllTiles();
        showSettled(0);
        const tile = control("networkTile");
        rightClickTile("networkTile", 30, 40);
        verify(sizeMenu().open, "right click");
        sizeMenu().close(false);
        tile.forceActiveFocus();
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        verify(sizeMenu().open, "Shift+F10");
        verify(sizeRow("klein").activeFocus, "with the first row in focus");
        keyClick(Qt.Key_Escape);
        verify(!sizeMenu().open);
        verify(tile.activeFocus, "Escape gives the tile the focus back");
        keyClick(Qt.Key_Menu);
        verify(sizeMenu().open, "the menu key");
        sizeMenu().close(false);
        const touch = touchEvent(tile);
        touch.press(0, tile, 40, 60).commit();
        tryVerify(() => sizeMenu().open, Tokens.durationLongPress * 3, "a long press");
        touch.release(0, tile, 40, 60).commit();
        verify(sizeMenu().open, "the release leaves it open");
        verify(!findChild(controls, "network").open, "no gesture opened the level");
    }

    function test_the_menu_has_the_heading_groesse_and_klein_and_breit_with_the_current_size_chosen() {
        giveAllTiles();
        controls.wide = ["bluetooth"];
        showSettled(0);
        rightClickTile("networkTile", 30, 40);
        const rows = Array.from(sizeMenu().rows);
        const heading = rows.findIndex(row => row.visible && row.text === "größe");
        compare(sizeMenu().items().map(row => row.text), ["klein", "breit"]);
        verify(heading >= 0 && heading < rows.indexOf(sizeRow("klein")), "the heading stands before the sizes");
        verify(sizeRow("klein").checked);
        verify(!sizeRow("breit").checked);
        compare(sizeRow("klein").kind, "radio");
        sizeMenu().close(false);
        rightClickTile("bluetoothTile", 30, 40);
        verify(!sizeRow("klein").checked);
        verify(sizeRow("breit").checked);
    }

    function test_the_menu_floats_in_the_panel_at_the_pointer() {
        giveAllTiles();
        showSettled(0);
        const tile = control("soundTile");
        rightClickTile("soundTile", 30, 40);
        compare(sizeMenu().parent, side.floatLayer);
        const at = tile.mapToItem(side.floatLayer, 30, 40);
        compare(sizeMenu().x, Math.round(at.x));
        compare(sizeMenu().y, Math.round(at.y));
    }

    function test_near_the_panels_edges_the_menu_turns_to_stay_space_m_inside_the_panel() {
        giveAllTiles();
        showSettled(0);
        const tile = control("sessionTile");
        rightClickTile("sessionTile", tile.width - 4, tile.height - 4);
        const floats = side.floatLayer;
        const menu = sizeMenu();
        verify(menu.x >= Tokens.spaceM, "leading edge");
        verify(menu.x + menu.width <= floats.width - Tokens.spaceM, "trailing edge");
        verify(menu.y >= Tokens.spaceM, "top");
        verify(menu.y + menu.height <= floats.height - Tokens.spaceM, "bottom");
        compare(menu.side, "above");
    }

    function test_choosing_breit_writes_the_list_toasts_and_the_tile_grows() {
        giveAllTiles();
        controls.wide = ["session"];
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        mouseClick(sizeRow("breit"));
        compare(wideAsked, [["session", "sound"]]);
        compare(toaster.open.text, "ton: breit");
        verify(!sizeMenu().open);
        compare(control("soundTile").columns, 2);
        verify(!findChild(controls, "sound").open, "choosing opened no level");
    }

    function test_choosing_a_size_from_the_keyboard_gives_the_tile_the_focus_back() {
        giveAllTiles();
        controls.wide = ["sound"];
        showSettled(0);
        const tile = control("soundTile");
        tile.forceActiveFocus();
        keyClick(Qt.Key_Menu);
        verify(sizeRow("breit").checked);
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Return);
        compare(wideAsked, [[]]);
        compare(toaster.open.text, "ton: klein");
        verify(tile.activeFocus);
    }

    function test_choosing_the_size_a_tile_has_writes_nothing_and_toasts_nothing() {
        giveAllTiles();
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        mouseClick(sizeRow("klein"));
        compare(wideAsked, []);
        compare(toaster.open, null);
        verify(!sizeMenu().open);
    }

    function test_ctrl_z_while_the_toast_stands_puts_that_tile_back_and_keeps_later_changes_of_others() {
        giveAllTiles();
        controls.wide = ["network"];
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        mouseClick(sizeRow("breit"));
        compare(controls.wide, ["network", "sound"]);
        controls.wide = ["network", "sound", "session"];
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(wideAsked[wideAsked.length - 1], ["network", "session"]);
        compare(control("soundTile").columns, 1);
        compare(control("sessionTile").columns, 2);
    }

    // A panel scrolled low, every tile wide, with the menu of its last tile open.
    function openMenuInScrolledPanel(): var {
        giveAllTiles();
        controls.wide = ["sound", "network", "bluetooth", "doNotDisturb", "battery", "session"];
        scene.height = 500;
        showSettled(0);
        const scroller = named("scroller");
        verify(scroller.interactive, "the panel scrolls");
        scroller.contentY = scroller.contentHeight - scroller.height;
        rightClickTile("sessionTile", 30, 40);
        verify(sizeMenu().open, "the menu opened");
        return scroller;
    }

    function test_a_scroll_that_moves_the_menus_tile_closes_the_menu() {
        const scroller = openMenuInScrolledPanel();
        const before = control("sessionTile").mapToItem(side.floatLayer, 0, 0).y;
        mouseWheel(scroller, 100, 100, 0, 240);
        tryVerify(() => !sizeMenu().open, 1000, "the menu goes with the scroll");
        verify(Math.abs(control("sessionTile").mapToItem(side.floatLayer, 0, 0).y - before) > Geometry.contextMenuScrollSlop, "the tile moved");
    }

    function test_a_scroll_by_no_more_than_the_slop_leaves_the_menu_open_and_one_by_more_closes_it() {
        const scroller = openMenuInScrolledPanel();
        scroller.contentY -= Geometry.contextMenuScrollSlop;
        verify(sizeMenu().open, "as far as the slop");
        scroller.contentY -= 1;
        verify(!sizeMenu().open, "beyond it");
    }

    function test_a_scroll_after_the_menu_closed_is_no_business_of_it() {
        const scroller = openMenuInScrolledPanel();
        sizeMenu().close(false);
        rightClickTile("sessionTile", 30, 40);
        verify(sizeMenu().open);
        mouseClick(sizeRow("klein"));
        verify(!sizeMenu().open);
        scroller.contentY -= 50;
        verify(!sizeMenu().open);
    }

    function test_ctrl_z_after_making_a_wide_tile_small_makes_it_wide_again_and_leaves_the_others() {
        giveAllTiles();
        controls.wide = ["sound", "session"];
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        mouseClick(sizeRow("klein"));
        compare(controls.wide, ["session"]);
        compare(toaster.open.text, "ton: klein");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(wideAsked[wideAsked.length - 1], ["session", "sound"]);
        compare(control("soundTile").columns, 2);
        compare(control("sessionTile").columns, 2);
        compare(control("networkTile").columns, 1);
    }

    function test_a_press_outside_the_menu_closes_it_and_reaches_what_lies_beneath() {
        giveAllTiles();
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        verify(sizeMenu().open);
        mouseClick(control("sessionTile"), 20, 20);
        verify(!sizeMenu().open);
        verify(findChild(controls, "session").open, "the press went on to the tile");
        compare(wideAsked, []);
    }

    function test_the_menu_closes_with_the_panel_and_when_its_tile_goes() {
        giveAllTiles();
        showSettled(0);
        rightClickTile("batteryTile", 30, 40);
        verify(sizeMenu().open);
        controls.battery.present = false;
        verify(!sizeMenu().open, "its tile has gone");
        rightClickTile("soundTile", 30, 40);
        verify(sizeMenu().open);
        side.close();
        tryVerify(() => !side.open, Tokens.durationModerate * 4);
        verify(!sizeMenu().open);
    }

    function test_while_the_settings_cannot_be_written_the_sizes_are_greyed_with_the_reason_and_change_nothing() {
        giveAllTiles();
        controls.wideReason = "datei nicht lesbar";
        showSettled(0);
        rightClickTile("soundTile", 30, 40);
        compare(sizeRow("breit").label, "breit (datei nicht lesbar)");
        verify(sizeRow("breit").disabled);
        mouseClick(sizeRow("breit"));
        compare(wideAsked, []);
        compare(toaster.open, null);
    }

    function test_every_tile_of_the_grid_has_the_size_menu() {
        giveAllTiles();
        showSettled(0);
        for (const name of ["soundTile", "networkTile", "bluetoothTile", "quietTile", "batteryTile", "sessionTile"])
            verify(control(name).hasMenu, name);
    }

    function test_contact_sheet_of_the_tile_sizes_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        testCase.height = 1100;
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(sizesSheetComponent, testCase);
            for (const frame of Array.from(findChild(sheet, "frames").children).filter(child => child.objectName === "frame")) {
                const panel = findChild(frame, "panel");
                giveSound(panel.controls);
                giveNetworks(panel.controls);
                giveBluetooth(panel.controls);
                giveBattery(panel.controls);
                giveDisplays(panel.controls);
                panel.controls.wide = frame.wide;
                KeyboardHand.pressed();
                panel.show(0);
            }
            waitForRendering(sheet);
            grabImage(sheet).save(`panel-sizes-sheet-${theme}.png`);
            sheet.destroy();
        }
    }

    function test_sperren_locks_the_session() {
        showLevel("session");
        mouseClick(control("lock"));
        compare(locksAsked, 1);
        compare(commands, []);
    }

    function test_sitzung_asks_for_the_session_banner_below_sperren() {
        showLevel("session");
        const sessionActions = control("sessionActions");
        compare(sessionActions.text, "sitzung …");
        verify(rowOf(sessionActions).y > rowOf(control("lock")).y, "in the level sitzung, below sperren");
        mouseClick(sessionActions);
        compare(sessionAsked, 1);
        compare(commands, [], "it runs nothing itself");
    }

    // The rows of a group that show, in their order.
    function shownRows(group: var): var {
        return Array.from(findChild(group, "rows").children).filter(row => row instanceof PanelRow && row.visible);
    }

    // The tooltip shows as drawn: its ink at its padding, left of the words.
    function drawnAsInk(tip: var): bool {
        waitForRendering(side);
        const at = tip.mapToItem(scene, Tokens.spaceS / 2, tip.height / 2);
        return Qt.colorEqual(grabImage(scene).pixel(at.x, at.y), Tokens.color.textPrimary);
    }

    function glyphOf(name: string): string {
        return findChild(control(name), "glyph").name;
    }

    function test_each_device_has_two_rows_its_select_then_its_mute_button_before_the_volume_slider() {
        const sound = giveSound(controls);
        sound.speakers.audio.volume = 0.62;
        const group = showLevel("sound");
        compare(findChild(group, "back").text, "zurück · ton", "under its back row, without a heading");
        compare(shownRows(group), [rowOf(inSound("outputDevice")), rowOf(inSound("outputVolume")), rowOf(inSound("inputDevice")), rowOf(inSound("inputVolume"))], "no row of its own for stumm");
        for (const kind of ["output", "input"]) {
            const select = inSound(`${kind}Device`);
            verify(!findChild(rowOf(select), "words").visible, `${kind}: no words before the select`);
            compare(select.mapToItem(rowOf(select), 0, 0).x, 0, kind);
            compare(select.width, rowOf(select).width, `${kind}: the select as wide as the row`);
            const row = rowOf(inSound(`${kind}Volume`));
            const box = findChild(inSound(`${kind}Mute`), "box");
            compare(rowOf(inSound(`${kind}Mute`)), row, `${kind}: the button stands in the volume's row`);
            compare(box.mapToItem(row, 0, 0).x, 0, `${kind}: the button at the start`);
            compare(box.width, Tokens.controlHeight, `${kind}: a square icon button`);
            const slider = inSound(`${kind}Volume`);
            compare(slider.mapToItem(row, 0, 0).x, box.width + Tokens.spaceM, `${kind}: the slider space-m after it`);
            compare(slider.mapToItem(row, slider.width, 0).x, row.width, `${kind}: to the end of the row`);
            compare(row.height, Tokens.controlHeight, `${kind}: on one line`);
        }
        compare(findChild(inSound("outputMute"), "glyph").name, "speaker");
        compare(findChild(inSound("inputMute"), "glyph").name, "microphone");
        compare(inSound("outputDevice").currentText, "Speakers");
        compare(inSound("inputDevice").currentText, "Microphone");
        compare(findChild(inSound("outputVolume"), "output").text, "62%");
        compare(findChild(inSound("outputVolume"), "output").font.features, Typeface.tabular, "in tabular figures");
        compare(inSound("outputDevice").Accessible.name, "ausgang Speakers", "the kind is read with the select");
        compare(inSound("inputDevice").Accessible.name, "eingang Microphone");
        compare(inSound("outputVolume").Accessible.name, "lautstärke ausgang");
        compare(inSound("inputVolume").Accessible.name, "lautstärke eingang");
    }

    function test_each_device_select_has_its_visible_field_label_above_it_space_xs_apart() {
        giveSound(controls);
        side.show(0);
        waitForRendering(side);
        for (const [kind, word] of [["output", "ausgang"], ["input", "eingang"]]) {
            const label = control(`${kind}DeviceLabel`);
            const select = control(`${kind}Device`);
            compare(label.text, word);
            compare(label.font.pixelSize, Tokens.fontSizeXs, `${kind}: xs`);
            compare(label.font.weight, Tokens.fontWeightSemibold, `${kind}: semibold`);
            compare(label.color, Tokens.color.textContrastHigh);
            compare(select.mapToItem(label, 0, 0).y, label.height + Tokens.spaceXs, `${kind}: select space-xs below its label`);
            compare(select.mapToItem(label, 0, 0).x, 0, `${kind}: at one start edge`);
            compare(rowOf(label).height, label.height + Tokens.spaceXs + select.height, `${kind}: the row holds both`);
        }
        compare(control("outputDevice").Accessible.name, "ausgang Speakers");
        compare(control("inputDevice").Accessible.name, "eingang Microphone");
    }

    function test_the_slider_sets_the_device_and_follows_changes_from_elsewhere() {
        const sound = giveSound(controls);
        showSettled(0);
        const slider = control("outputVolume");
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(sound.speakers.audio.volume, 0.51, "a step up sets the device's volume");
        sound.speakers.audio.volume = 0.8;
        compare(slider.value, 0.8, "a key or an app moves the slider");
        compare(findChild(slider, "output").text, "80%");
        sound.speakers.audio.volume = 1.4;
        compare(slider.value, 1, "a raised volume shows as the end of the scale");
        control("inputVolume").forceActiveFocus();
        keyClick(Qt.Key_Left);
        compare(sound.microphone.audio.volume, 0.49, "the microphone the same");
    }

    function test_the_outputs_volume_is_told_as_set_at_each_key_and_once_the_pointer_lets_go_the_microphones_never() {
        const sound = giveSound(controls);
        showSettled(0);
        const set = createTemporaryObject(spyComponent, testCase, { target: controls, signalName: "volumeSet" });
        const slider = control("outputVolume");
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        compare(set.count, 2);
        const at = share => slider.mapToItem(scene, slider.width * share, slider.height / 2);
        mousePress(scene, at(0.3).x, at(0.3).y);
        mouseMove(scene, at(0.5).x, at(0.5).y);
        mouseMove(scene, at(0.6).x, at(0.6).y);
        compare(set.count, 2, "nothing while the pointer holds it");
        const held = sound.speakers.audio.volume;
        mouseRelease(scene, at(0.6).x, at(0.6).y);
        compare(set.count, 3);
        compare(sound.speakers.audio.volume, held, "the device has the new volume by then");
        sound.speakers.audio.volume = 0.2;
        control("inputVolume").forceActiveFocus();
        keyClick(Qt.Key_Left);
        compare(set.count, 3, "neither a change from elsewhere nor the microphone");
    }

    function test_the_button_mutes_its_device_strikes_its_glyph_through_and_rests_the_slider_whose_value_says_stumm() {
        const sound = giveSound(controls);
        sound.speakers.audio.volume = 0.62;
        showLevel("sound");
        const slider = inSound("outputVolume");
        mouseClick(findChild(inSound("outputMute"), "box"));
        verify(sound.speakers.audio.muted, "a press mutes the device");
        compare(findChild(inSound("outputMute"), "glyph").name, "speaker-muted");
        verify(slider.disabled, "the slider rests");
        compare(findChild(slider, "output").text, "stumm", "its value says why");
        compare(findChild(slider, "output").color, Tokens.color.disabled, "in grey");
        compare(slider.Accessible.description, "stumm");
        verify(!findChild(slider, "why").visible, "and nothing below says it again");
        compare(rowOf(slider).height, Tokens.controlHeight);
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(sound.speakers.audio.volume, 0.62, "a resting slider takes no step");
        mouseClick(findChild(inSound("outputMute"), "box"));
        verify(!sound.speakers.audio.muted, "a second press brings the sound back");
        compare(findChild(inSound("outputMute"), "glyph").name, "speaker");
        verify(!slider.disabled);
        compare(findChild(slider, "output").text, "62%");
        mouseClick(findChild(inSound("inputMute"), "box"));
        verify(sound.microphone.audio.muted, "the microphone the same");
        compare(findChild(inSound("inputMute"), "glyph").name, "microphone-muted");
        verify(inSound("inputVolume").disabled);
        verify(!sound.speakers.audio.muted, "only its own device");
    }

    function test_a_mute_from_elsewhere_shows_at_once_in_the_glyph_the_slider_and_the_name() {
        const sound = giveSound(controls);
        side.show(0);
        sound.speakers.audio.muted = true;
        compare(glyphOf("outputMute"), "speaker-muted");
        verify(control("outputVolume").disabled);
        compare(findChild(control("outputVolume"), "output").text, "stumm");
        compare(control("outputMute").Accessible.name, "ausgang ton an");
        sound.speakers.audio.muted = false;
        compare(glyphOf("outputMute"), "speaker");
        verify(!control("outputVolume").disabled);
        compare(findChild(control("outputVolume"), "output").text, "50%");
        sound.microphone.audio.muted = true;
        compare(glyphOf("inputMute"), "microphone-muted");
        verify(control("inputVolume").disabled);
    }

    function test_a_level_shorter_than_the_grid_leaves_no_tile_showing_cut_off_data() {
        return [{ tag: "a tile of the first row", level: "sound" }, { tag: "a tile of the last row", level: "session" }, { tag: "a tile between", level: "quiet" }];
    }

    function test_a_level_shorter_than_the_grid_leaves_no_tile_showing_cut_off(data) {
        giveAreas(true);
        // One tile to a row, so the grid is taller than any level.
        controls.wide = ["sound", "network", "bluetooth", "doNotDisturb", "battery", "session"];
        const level = showLevel(data.level);
        const tiles = shownAreas().map(([tile]) => control(tile));
        const partly = tiles.filter(tile => level.cuts(tile));
        verify(partly.length > 0, `premise: the level ends within a row of the grid: ${level.y} to ${level.y + level.height}`);
        for (const tile of tiles) {
            const top = tileTop(tile);
            const inPart = [level.y, level.y + level.height].some(edge => edge > top + 1 && edge < top + tile.height - 1);
            compare(tile.opacity, inPart ? 0 : 1, `${tile.objectName}: from ${top}`);
        }
        side.reveal(null);
        verify(tiles.every(tile => tile.opacity === 1), "back at the grid every tile shows");
    }

    function test_a_change_of_the_tiles_sizes_beside_an_open_level_leaves_no_tile_showing_cut_off_data() {
        return ["sound", "network", "quiet", "session"].map(level => ({ tag: level, level }));
    }

    function test_a_change_of_the_tiles_sizes_beside_an_open_level_leaves_no_tile_showing_cut_off(data) {
        giveAreas(true);
        testCase.height = 1100;
        const level = showLevel(data.level);
        for (const wide of [["session"], ["sound", "session"], ["sound"], ["sound", "network"], ["sound", "network", "bluetooth", "doNotDisturb"], []]) {
            controls.wide = wide;
            waitForFrame(side);
            for (const [name] of shownAreas())
                compare(control(name).opacity === 0, level.cuts(control(name)), `${name}, wide: ${JSON.stringify(wide)}`);
        }
    }

    function test_opened_by_the_keyboard_no_tip_covers_the_title_and_the_first_control_tips_when_focus_comes_back() {
        giveSound(controls);
        showSettled(0);
        const mute = control("outputMute");
        verify(mute.activeFocus, "premise: the mute button has focus");
        verify(!named("tip").visible, "no tip over the title");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
        verify(mute.activeFocus);
        verify(named("tip").visible, "focus the person moved there brings it");
    }

    function test_opened_on_the_first_control_a_pointer_resting_on_it_still_brings_its_tip() {
        giveSound(controls);
        showSettled(0);
        mouseMove(control("outputMute"));
        tryVerify(() => named("tip").visible, Tokens.durationTipDelay * 4);
    }

    function test_the_mute_button_is_named_and_tipped_by_what_a_press_does() {
        const sound = giveSound(controls);
        side.show(0);
        const button = control("outputMute");
        compare(button.Accessible.name, "ausgang stumm schalten");
        compare(control("inputMute").Accessible.name, "eingang stumm schalten");
        keyClick(Qt.Key_Tab);
        button.forceActiveFocus();
        compare(Tips.target, findChild(button, "box"), "keyboard focus shows its tip");
        compare(Tips.text, "stumm schalten");
        keyClick(Qt.Key_Space);
        compare(button.Accessible.name, "ausgang ton an");
        compare(Tips.text, "ton an", "the tip that shows says the new words");
        sound.speakers.audio.muted = false;
        compare(button.Accessible.name, "ausgang stumm schalten", "both follow a change from elsewhere");
        compare(Tips.text, "stumm schalten");
    }

    function test_the_panel_draws_the_tip_of_its_control_above_it_and_scrolling_hides_it() {
        giveSound(controls);
        const level = showLevel("sound");
        const tip = named("tip");
        const words = findChild(tip, "words");
        const box = findChild(inSound("outputMute"), "box");
        verify(!tip.visible);
        inSound("outputMute").forceActiveFocus();
        verify(tip.visible, "the panel's window draws its own tips");
        compare(words.text, "stumm schalten");
        const at = box.mapToItem(tip.parent, 0, 0);
        compare(tip.side, "above");
        compare(tip.y, Math.round(at.y - Tokens.tipGap - tip.height), "tip-gap above its control");
        verify(tip.x < at.x + box.width && tip.x + tip.width > at.x, "over it");
        compare(tip.x, Tokens.spaceM, "space-m from the panel's leading edge");
        verify(drawnAsInk(tip), "an ink strip");
        keyClick(Qt.Key_Space);
        verify(tip.visible);
        compare(words.text, "ton an", "it says what the next press does");
        level.contentY = 1;
        verify(!tip.visible, "scrolling hides it");
    }

    function test_escape_hides_a_tip_that_shows_and_only_a_second_escape_closes_the_panel() {
        giveSound(controls);
        showSettled(0);
        const tip = named("tip");
        keyClick(Qt.Key_Tab);
        control("outputMute").forceActiveFocus();
        verify(tip.visible);
        keyClick(Qt.Key_Escape);
        verify(!tip.visible, "the tip takes Escape first");
        verify(side.open, "the panel stays open");
        verify(control("outputMute").activeFocus, "and its control keeps the focus");
        keyClick(Qt.Key_Escape);
        verify(!side.open, "a second Escape closes it");
    }

    function test_a_press_anywhere_in_the_panel_hides_a_tip_and_reaches_what_it_lands_on() {
        const sound = giveSound(controls);
        showSettled(0);
        const tip = named("tip");
        const slider = control("outputVolume");
        keyClick(Qt.Key_Tab);
        control("outputMute").forceActiveFocus();
        verify(tip.visible);
        mousePress(slider, slider.width / 4, slider.height / 2);
        verify(!tip.visible, "a press on the slider hides it");
        verify(sound.speakers.audio.volume < 0.5, "and the slider takes the press");
        mouseRelease(slider, slider.width / 4, slider.height / 2);
        KeyboardHand.led();
        control("inputMute").forceActiveFocus();
        verify(tip.visible);
        const ground = findChild(side, "ground");
        mousePress(ground, ground.width / 2, ground.height - Tokens.spaceL / 2, Qt.RightButton);
        verify(!tip.visible, "a press of any button on the bare ground hides it too");
        mouseRelease(ground, ground.width / 2, ground.height - Tokens.spaceL / 2, Qt.RightButton);
        verify(side.open);
    }

    function test_ton_works_from_the_keyboard() {
        const sound = giveSound(controls);
        sound.speakers.audio.volume = 0.6;
        showLevel("sound");
        verify(inSound("outputDevice").activeFocus, "the first control");
        keyClick(Qt.Key_Tab);
        verify(inSound("outputMute").activeFocus, "Tab to the button");
        keyClick(Qt.Key_Space);
        verify(sound.speakers.audio.muted, "Space mutes");
        keyClick(Qt.Key_Down);
        verify(inSound("outputVolume").activeFocus, "↓ to the slider, which a keyboard still reaches while it rests");
        keyClick(Qt.Key_Right);
        compare(sound.speakers.audio.volume, 0.6);
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(inSound("outputMute").activeFocus, "Shift+Tab back to the button");
        keyClick(Qt.Key_Return);
        verify(!sound.speakers.audio.muted, "Enter brings the sound back");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Right);
        compare(sound.speakers.audio.volume, 0.61, "then the slider steps");
        keyClick(Qt.Key_Tab);
        verify(inSound("inputDevice").activeFocus, "Tab on to the input's select");
        keyClick(Qt.Key_Tab);
        verify(inSound("inputMute").activeFocus);
        keyClick(Qt.Key_Enter);
        verify(sound.microphone.audio.muted, "the microphone the same");
        keyClick(Qt.Key_Up);
        verify(inSound("inputDevice").activeFocus, "↑ back to its select");
    }

    function test_rows_follow_another_default_device() {
        const sound = giveSound(controls);
        side.show(0);
        sound.headphones.audio.volume = 0.3;
        controls.output = sound.headphones;
        compare(control("outputDevice").currentText, "Headphones");
        compare(control("outputVolume").value, 0.3);
    }

    function test_above_the_grid_there_is_a_slider_for_each_display_with_its_name_and_percent() {
        giveDisplays(controls);
        side.show(0);
        waitForRendering(side);
        const slider = control("display0Brightness");
        compare(findChild(rowOf(slider), "words").text, "helligkeit Built-in Screen");
        compare(slider.value, 0.2);
        compare(findChild(slider, "output").text, "20%");
        compare(findChild(slider, "output").font.features, Typeface.tabular);
        compare(slider.Accessible.name, "helligkeit Built-in Screen");
        compare(control("display1Brightness").value, 0.3);
        compare(slider.width, rowOf(slider).width, "as wide as the row, below its words");
    }

    function test_a_step_of_a_brightness_slider_asks_for_that_display_in_its_own_units() {
        giveDisplays(controls);
        side.show(0);
        control("display1Brightness").forceActiveFocus();
        keyClick(Qt.Key_Right);
        control("display0Brightness").forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(brightnessSets, [["display1", 31], ["display0", 54]]);
    }

    function test_a_brightness_slider_follows_a_change_from_elsewhere() {
        const displays = giveDisplays(controls);
        side.show(0);
        control("display0Brightness").forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(control("display0Brightness").value, 0.21, "a step ends the slider's binding");
        displays.setProperty(0, "brightness", 102);
        compare(control("display0Brightness").value, 0.4);
        compare(findChild(control("display0Brightness"), "output").text, "40%");
        displays.setProperty(1, "max", 200);
        compare(control("display1Brightness").value, 0.15, "a new range moves it too");
        compare(brightnessSets, [["display0", 54]], "following asks for nothing more than the step");
    }

    function test_a_brightness_slider_held_by_the_pointer_ignores_changes_until_released() {
        const displays = giveDisplays(controls);
        showSettled(0);
        const slider = control("display1Brightness");
        const track = findChild(slider, "track");
        mousePress(track, track.width / 2, 3);
        verify(slider.pressed);
        const held = slider.value;
        displays.setProperty(1, "brightness", 90);
        compare(slider.value, held, "an echo of an earlier value does not pull the thumb back");
        mouseRelease(track, track.width / 2, 3);
        compare(slider.value, 0.9, "released, it shows what powerdevil last told");
    }

    function test_a_display_that_comes_and_goes_adds_and_removes_its_slider() {
        const displays = giveDisplays(controls);
        side.show(0);
        displays.append({ name: "display2", title: "Tablet", brightness: 5, max: 10 });
        compare(control("display2Brightness").value, 0.5);
        displays.remove(0);
        verify(!control("display0Brightness"));
        compare(control("display1Brightness").value, 0.3, "the others keep their place and value");
    }

    function test_without_audio_devices_ton_falls_away_and_without_an_input_only_its_rows_go() {
        const sound = giveSound(controls);
        showLevel("sound");
        controls.input = null;
        verify(control("soundTile").visible);
        verify(!rowOf(inSound("inputDevice")).visible);
        verify(!rowOf(inSound("inputVolume")).visible);
        controls.output = null;
        verify(!control("soundTile").visible, "its tile falls away");
    }

    function test_each_stream_another_program_plays_has_a_row_in_ton_between_the_output_and_the_input() {
        giveSound(controls);
        giveStreams(controls);
        const group = showLevel("sound");
        const rows = streamRows();
        compare(shownRows(group), [rowOf(inSound("outputDevice")), rowOf(inSound("outputVolume")), ...rows, rowOf(inSound("inputDevice")), rowOf(inSound("inputVolume"))]);
        compare(rows.map(row => row.label), ["Firefox · AudioStream · 1", "Firefox · AudioStream · 2", "Elisa · Gymnopédie No. 1"], "one row per stream, in the order they came, the two alike numbered");
        for (const row of rows) {
            const words = findChild(row, "words");
            const button = findChild(row, "streamMute");
            const slider = findChild(row, "streamVolume");
            compare(words.x, Geometry.iconSize + Tokens.spaceS, `${row.label}: the words space-s after the icon's room`);
            compare(button.mapToItem(row, 0, 0).y, words.height + Tokens.spaceXs, `${row.label}: the controls space-xs below the words`);
            compare(findChild(button, "box").mapToItem(row, 0, 0).x, 0, `${row.label}: the button at the start`);
            compare(slider.mapToItem(row, 0, 0).x, findChild(button, "box").width + Tokens.spaceM, `${row.label}: the slider space-m after it`);
            compare(slider.mapToItem(row, slider.width, 0).x, row.width, `${row.label}: to the end of the row`);
            compare(findChild(button, "glyph").name, "speaker");
        }
        const icon = findChild(rows[0], "icon");
        verify(icon.visible);
        compare(icon.source, Qt.resolvedUrl("pictures/blue-32.png"), "the program's icon");
        compare(icon.width, Geometry.iconSize, "20px in a row");
        compare(icon.mapToItem(rows[0], 0, 0).x, 0, "at the start");
        verify(!findChild(rows[2], "icon").visible, "none where the theme lacks it");
        compare(findChild(rows[2], "words").x, findChild(rows[0], "words").x, "its words start where the others do");
        compare(findChild(findChild(rows[1], "streamVolume"), "output").text, "40%");
        compare(findChild(findChild(rows[2], "streamVolume"), "output").text, "70%");
    }

    function test_streams_with_the_same_words_are_numbered_in_the_order_they_came_and_the_screen_reader_says_the_number() {
        giveSound(controls);
        giveStreams(controls);
        showLevel("sound");
        const rows = streamRows();
        compare(findChild(rows[0], "streamVolume").Accessible.name, "lautstärke Firefox · AudioStream · 1");
        compare(findChild(rows[1], "streamVolume").Accessible.name, "lautstärke Firefox · AudioStream · 2");
        compare(findChild(rows[1], "streamMute").Accessible.name, "Firefox · AudioStream · 2 stumm schalten");
        compare(findChild(rows[2], "streamVolume").Accessible.name, "lautstärke Elisa · Gymnopédie No. 1", "the stream alone is not numbered");
    }

    function test_a_stream_listed_earlier_that_starts_playing_along_later_takes_the_next_number_like_its_row() {
        giveSound(controls);
        controls.ownProcessId = 1000;
        const alike = { "application.name": "Firefox", "media.name": "AudioStream" };
        const first = reportingStream(93, Object.assign({ "media.role": "notification" }, alike));
        controls.streams = [first, reportingStream(94, alike), reportingStream(95, alike)];
        showLevel("sound");
        first.properties = Object.assign({}, first.properties, { "media.role": "Music" });
        tryVerify(() => streamRows().length === 3);
        compare(streamRows().map(row => row.nodeId), [94, 95, 93]);
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream · 1", "Firefox · AudioStream · 2", "Firefox · AudioStream · 3"]);
    }

    function test_a_sound_or_the_shells_own_stream_with_the_same_words_gives_a_lone_row_no_number() {
        giveSound(controls);
        controls.ownProcessId = 1000;
        controls.streams = [
            stream(84, { "application.name": "Firefox", "media.name": "AudioStream", "media.role": "event" }, 0.5),
            stream(85, { "application.name": "Firefox", "media.name": "AudioStream", "application.process.id": "1000" }, 0.5),
            stream(86, { "application.name": "Firefox", "media.name": "AudioStream" }, 0.5)
        ];
        showLevel("sound");
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream"]);
    }

    function test_when_the_first_of_two_alike_streams_ends_the_other_loses_its_number() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        controls.streams = [streams.otherTab, streams.music];
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream", "Elisa · Gymnopédie No. 1"]);
    }

    function test_when_the_first_of_three_alike_streams_ends_the_others_count_on_from_one() {
        giveSound(controls);
        const streams = giveStreams(controls);
        const third = stream(54, { "application.name": "Firefox", "media.name": "AudioStream" }, 0.2);
        controls.streams = [streams.tab, streams.otherTab, streams.music, third];
        showLevel("sound");
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream · 1", "Firefox · AudioStream · 2", "Elisa · Gymnopédie No. 1", "Firefox · AudioStream · 3"]);
        controls.streams = [streams.otherTab, streams.music, third];
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream · 1", "Elisa · Gymnopédie No. 1", "Firefox · AudioStream · 2"]);
    }

    function test_streams_that_differ_in_the_program_or_in_what_they_play_are_not_numbered() {
        giveSound(controls);
        controls.streams = [
            stream(81, { "application.name": "Firefox", "media.name": "AudioStream" }, 0.5),
            stream(82, { "application.name": "Firefox", "media.name": "Playback" }, 0.5),
            stream(83, { "application.name": "Chromium", "media.name": "AudioStream" }, 0.5)
        ];
        showLevel("sound");
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream", "Firefox · Playback", "Chromium · AudioStream"]);
    }

    function test_a_stream_without_media_name_or_icons_shows_the_program_alone_with_its_words_at_the_start() {
        giveSound(controls);
        controls.streams = [stream(61, { "application.name": "mpv" }, 0.5), stream(62, {}, 0.5)];
        showLevel("sound");
        const rows = streamRows();
        compare(rows.map(row => row.label), ["mpv", "node-62"], "the node's name where the program gives none");
        compare(findChild(rows[0], "words").x, 0, "without an icon in the list, no room for one");
    }

    function test_only_the_playback_streams_of_other_programs_have_rows() {
        giveSound(controls);
        controls.ownProcessId = 1000;
        controls.streams = [
            stream(71, { "media.class": "Stream/Input/Audio", "application.name": "Recorder" }, 0.5),
            stream(72, { "media.class": "Stream/Input/Audio", "stream.capture.sink": "true", "application.name": "Meter" }, 0.5),
            stream(73, { "media.class": "Stream/Output/Video", "application.name": "KWin" }, 0.5),
            stream(74, { "application.name": "Shell", "application.process.id": "1000" }, 0.5),
            stream(75, { "media.class": "Audio/Sink", "application.name": "Card" }, 0.5),
            stream(78, { "application.name": "canberra-gtk-play", "media.role": "event" }, 0.5),
            stream(79, { "application.name": "Chat", "media.role": "Notification" }, 0.5),
            Object.assign(stream(76, {}, 0.5), { properties: {} }),
            stream(77, { "application.name": "Player" }, 0.5)
        ];
        showLevel("sound");
        compare(streamRows().map(row => row.label), ["Player"], "no recording, monitor, video, own, device, untracked or event stream");
    }

    function test_a_streams_button_and_slider_set_that_stream_alone_and_follow_changes_from_elsewhere() {
        const sound = giveSound(controls);
        sound.speakers.audio.volume = 0.6;
        const streams = giveStreams(controls);
        showLevel("sound");
        const row = streamRows()[1];
        const slider = findChild(row, "streamVolume");
        mouseClick(findChild(findChild(row, "streamMute"), "box"));
        verify(streams.otherTab.audio.muted, "a press mutes the stream");
        compare(findChild(findChild(row, "streamMute"), "glyph").name, "speaker-muted");
        verify(slider.disabled, "its slider rests");
        compare(findChild(slider, "output").text, "stumm", "its value says why");
        compare(findChild(slider, "output").color, Tokens.color.disabled, "in grey");
        verify(!streams.tab.audio.muted && !streams.music.audio.muted && !sound.speakers.audio.muted, "nothing else is muted");
        mouseClick(findChild(findChild(row, "streamMute"), "box"));
        verify(!streams.otherTab.audio.muted, "a second press brings it back");
        slider.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(streams.otherTab.audio.volume, 0.41, "a step sets the stream's volume");
        compare(streams.tab.audio.volume, 1, "the other tab keeps its own");
        compare(sound.speakers.audio.volume, 0.6, "the output keeps its own");
        streams.otherTab.audio.volume = 0.8;
        compare(slider.value, 0.8, "a change from elsewhere moves the slider");
        streams.otherTab.audio.muted = true;
        compare(findChild(findChild(row, "streamMute"), "glyph").name, "speaker-muted", "a mute from elsewhere shows at once");
        verify(slider.disabled);
    }

    function test_a_streams_controls_are_named_by_its_words_and_what_a_press_does() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        const row = streamRow("Elisa · Gymnopédie No. 1");
        const button = findChild(row, "streamMute");
        compare(button.Accessible.name, "Elisa · Gymnopédie No. 1 stumm schalten");
        compare(findChild(row, "streamVolume").Accessible.name, "lautstärke Elisa · Gymnopédie No. 1");
        button.forceActiveFocus();
        compare(Tips.text, "stumm schalten");
        keyClick(Qt.Key_Space);
        verify(streams.music.audio.muted);
        compare(button.Accessible.name, "Elisa · Gymnopédie No. 1 ton an");
        compare(Tips.text, "ton an");
    }

    function test_the_keyboard_reaches_each_streams_button_and_slider_between_the_output_and_the_input() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        inSound("outputVolume").forceActiveFocus();
        for (const row of streamRows()) {
            keyClick(Qt.Key_Tab);
            verify(findChild(row, "streamMute").activeFocus, `Tab to the button of ${row.label}`);
            keyClick(Qt.Key_Down);
            verify(findChild(row, "streamVolume").activeFocus, `↓ to its slider`);
        }
        keyClick(Qt.Key_Left);
        compare(streams.music.audio.volume, 0.69, "the slider steps its stream");
        keyClick(Qt.Key_Tab);
        verify(inSound("inputDevice").activeFocus, "then on to the input");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(findChild(streamRows()[2], "streamVolume").activeFocus, "Shift+Tab back");
    }

    function test_a_stream_that_comes_is_appended_and_once_the_rows_below_have_made_room_arrives_from_above_with_a_fade() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        Prefs.motion = "on";
        const presence = findChild(controls, "streamPresence");
        const input = rowOf(inSound("inputDevice"));
        const player = stream(54, { "application.name": "Haruna", "media.name": "clip.mkv" }, 0.9);
        controls.streams = [streams.tab, streams.otherTab, streams.music, player];
        const rows = streamRows();
        compare(rows.map(row => row.label).pop(), "Haruna · clip.mkv", "appended after the others");
        const coming = presence.moving.find(motion => motion.item === rows[3]);
        verify(coming, "it arrives");
        compare(coming.from.y, -Geometry.arriveShift, "from just above");
        compare(coming.from.opacity, 0, "with a fade");
        compare(coming.duration, Tokens.durationModerate);
        compare(coming.curve, Tokens.easeLanding);
        const making = presence.moving.find(motion => motion.item === input);
        verify(making, "the input's row glides down");
        compare(making.from.y, -(rows[3].height + Tokens.spaceM), "from where it stood, the new row and its space higher");
        compare(making.duration, Tokens.durationModerate);
        compare(rows[3].opacity, 0, "unseen while they make room");
        const glided = presence.moving.filter(motion => !motion.fades).map(glide => Glide.record(glide, "progress"));
        const shows = Glide.record(rows[3], "opacity");
        tryVerify(() => !presence.running, Tokens.durationModerate * 4);
        const landed = Math.max(...glided.map(steps => steps[steps.length - 1].order));
        verify(shows.length > 0 && shows.every(step => step.order > landed), "it fades in only once every row below has glided to its place");
        compare(rows[3].opacity, 1, "whole once it rests");
    }

    function test_a_stream_that_ends_leaves_as_it_was_drifting_to_the_trailing_edge_and_the_rest_close_the_gap() {
        giveSound(controls);
        const streams = giveStreams(controls);
        streams.tab.audio.muted = true;
        showLevel("sound");
        Prefs.motion = "on";
        const presence = findChild(controls, "streamPresence");
        const leaving = streamRows()[0];
        const below = streamRows()[1];
        const gap = leaving.height + Tokens.spaceM;
        controls.streams = [streams.otherTab, streams.music];
        const going = presence.moving.find(motion => motion.item === leaving);
        verify(going, "it leaves");
        compare(going.to.x, Geometry.leaveRowDrift, "towards the trailing edge");
        compare(going.to.opacity, 0, "with a fade");
        compare(going.duration, Tokens.durationQuick);
        compare(going.curve, Tokens.easeOut);
        compare(leaving.label, "Firefox · AudioStream · 1", "showing its words");
        compare(findChild(findChild(leaving, "streamMute"), "glyph").name, "speaker-muted", "and its state");
        tryVerify(() => streamRows().length === 2, Tokens.durationShort * 4, "then it is gone");
        const closing = presence.moving.find(motion => motion.item === below);
        verify(closing, "the next row glides up");
        compare(closing.from.y, gap, "from where it stood, the gone row and its space lower");
        compare(closing.curve, Tokens.easeBase);
    }

    function test_the_focus_in_a_stream_row_that_ends_goes_to_the_next_row_at_the_end_to_the_one_before_and_with_none_to_the_control_before_the_rows() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        const rows = streamRows();
        findChild(rows[0], "streamVolume").forceActiveFocus();
        controls.streams = [streams.otherTab, streams.music];
        verify(findChild(rows[1], "streamMute").activeFocus, "the next row's first control");
        tryVerify(() => streamRows().length === 2);
        findChild(streamRows()[1], "streamMute").forceActiveFocus();
        controls.streams = [streams.otherTab];
        verify(findChild(streamRows()[0], "streamMute").activeFocus, "at the end, the one before");
        tryVerify(() => streamRows().length === 1);
        const before = streamRows()[0].nextItemInFocusChain(false);
        verify(before !== null && !rows.includes(rowOf(before)), "a stop above the rows exists");
        findChild(streamRows()[0], "streamMute").forceActiveFocus();
        controls.streams = [];
        verify(before.activeFocus, "none left: the stop before the rows");
    }

    function test_the_focus_stays_where_it_is_when_a_stream_row_without_it_ends() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        const kept = findChild(streamRows()[2], "streamVolume");
        kept.forceActiveFocus();
        controls.streams = [streams.otherTab, streams.music];
        verify(kept.activeFocus);
    }

    function test_a_stream_that_names_a_new_track_while_another_leaves_shows_it_and_the_leaving_goes_on() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        Prefs.motion = "on";
        const presence = findChild(controls, "streamPresence");
        const leaving = streamRows()[0];
        controls.streams = [streams.otherTab, streams.music];
        verify(presence.moving.some(motion => motion.item === leaving), "the tab leaves");
        // Quickshell hands the same node with new properties; the stand-in is a new object with the same id.
        const renamed = Object.assign({}, streams.music, {
            properties: Object.assign({}, streams.music.properties, { "media.name": "Gnossienne No. 1" })
        });
        controls.streams = [streams.otherTab, renamed];
        verify(presence.moving.some(motion => motion.item === leaving), "the tab goes on leaving");
        compare(streamRows().length, 3, "in its place meanwhile");
        compare(streamRows()[2].label, "Elisa · Gnossienne No. 1", "the player shows its new track");
        tryVerify(() => streamRows().length === 2, Tokens.durationShort * 4, "then the tab is gone");
    }

    function test_two_streams_that_end_one_after_the_other_while_new_rows_still_fade_in_the_second_a_new_one_itself_leave_and_the_focus_ends_in_a_row_that_stays() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        Prefs.motion = "on";
        const presence = findChild(controls, "streamPresence");
        const player = stream(54, { "application.name": "Haruna", "media.name": "clip.mkv" }, 0.9);
        const chime = stream(55, { "application.name": "Kate", "media.name": "chime.ogg" }, 0.5);
        controls.streams = [streams.tab, streams.otherTab, streams.music, player, chime];
        const coming = streamRows()[3];
        const brief = streamRows()[4];
        findChild(streamRows()[0], "streamVolume").forceActiveFocus();
        tryVerify(() => brief.opacity > 0 && brief.opacity < 1, Tokens.durationModerate * 4, "the new rows fade in");
        controls.streams = [streams.otherTab, streams.music, player, chime];
        controls.streams = [streams.otherTab, streams.music, player];
        tryVerify(() => streamRows().length === 3, Tokens.durationShort * 4, "both are gone");
        tryVerify(() => !presence.running, Tokens.durationModerate * 4, "and every row has come to rest");
        compare(streamRows().map(row => row.label), ["Firefox · AudioStream", "Elisa · Gymnopédie No. 1", "Haruna · clip.mkv"]);
        compare(coming.opacity, 1, "the new row that stays whole");
        verify(findChild(streamRows()[0], "streamMute").activeFocus, "the focus went on to the next row");
    }

    function test_under_reduced_motion_streams_come_and_go_at_once() {
        giveSound(controls);
        const streams = giveStreams(controls);
        showLevel("sound");
        controls.streams = [streams.music];
        compare(streamRows().map(row => row.label), ["Elisa · Gymnopédie No. 1"]);
        controls.streams = [streams.music, streams.tab];
        compare(streamRows().map(row => row.label), ["Elisa · Gymnopédie No. 1", "Firefox · AudioStream"]);
        verify(!findChild(controls, "streamPresence").running);
    }

    function test_without_streams_ton_shows_its_device_rows_alone() {
        giveSound(controls);
        showLevel("sound");
        compare(streamRows(), []);
        compare(shownRows(findChild(controls, "sound")).length, 4);
    }

    function test_the_output_select_opens_a_list_floating_over_the_rows_below_and_a_click_asks_for_another_default() {
        const sound = giveSound(controls);
        showLevel("sound");
        const select = inSound("outputDevice");
        const volumeRow = rowOf(inSound("outputVolume"));
        const before = volumeRow.mapToItem(controls, 0, 0).y;
        mouseClick(findChild(select, "box"));
        verify(select.expanded);
        const options = optionRows(select);
        compare(options.map(row => row.text), ["Speakers", "Headphones"]);
        compare(options.map(row => row.checked), [true, false], "the default carries the tick");
        compare(volumeRow.mapToItem(controls, 0, 0).y, before, "the volume's row stays where it was");
        waitForRendering(side);
        mouseClick(options[1]);
        compare(chosenDevices, [sound.headphones], "a click chooses");
        verify(!select.expanded);
        compare(select.currentText, "Speakers", "the default PipeWire has, until it changes");
        controls.output = sound.headphones;
        compare(select.currentText, "Headphones");
        verify(findChild(findChild(controls, "sound"), "rows").visible, "the rows stay in place");
    }

    function test_the_input_select_lists_the_inputs() {
        const sound = giveSound(controls);
        showLevel("sound");
        const select = inSound("inputDevice");
        mouseClick(findChild(select, "box"));
        const options = optionRows(select);
        compare(options.map(row => row.text), ["Microphone", "Headset Microphone"]);
        waitForRendering(side);
        mouseClick(options[1]);
        compare(chosenDevices, [sound.headset]);
    }

    function test_from_the_keyboard_its_list_opens_a_device_is_chosen_and_the_focus_stays() {
        const sound = giveSound(controls);
        showLevel("sound");
        const select = inSound("outputDevice");
        verify(select.activeFocus, "the first control of ton");
        keyClick(Qt.Key_Return);
        verify(select.expanded);
        const options = optionRows(select);
        verify(options[0].activeFocus, "the keys start on the default");
        keyClick(Qt.Key_Down);
        verify(options[1].activeFocus);
        keyClick(Qt.Key_Down);
        verify(options[0].activeFocus, "↓ goes around the list rather than on in the panel");
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Return);
        compare(chosenDevices, [sound.headphones], "Enter chooses");
        verify(!select.expanded);
        verify(select.activeFocus, "the focus stays on the select");
        verify(side.open);
    }

    function test_closed_the_arrows_on_the_select_ask_for_another_device_without_opening_it() {
        const sound = giveSound(controls);
        showLevel("sound");
        const select = inSound("outputDevice");
        verify(select.activeFocus);
        keyClick(Qt.Key_Down);
        compare(chosenDevices, [sound.headphones]);
        verify(!select.expanded);
        verify(select.activeFocus, "the focus stays on the select");
        controls.output = sound.headphones;
        keyClick(Qt.Key_Down);
        verify(select.activeFocus, "↓ on the last device stays on the select rather than walking on in the panel");
        compare(chosenDevices, [sound.headphones]);
        keyClick(Qt.Key_Up);
        compare(chosenDevices, [sound.headphones, sound.speakers]);
        controls.output = sound.speakers;
        keyClick(Qt.Key_Up);
        verify(select.activeFocus, "↑ on the first device stays on the select");
        compare(chosenDevices, [sound.headphones, sound.speakers]);
    }

    function test_escape_closes_the_list_and_leaves_the_level_and_the_panel_open() {
        giveSound(controls);
        showLevel("sound");
        const select = inSound("outputDevice");
        keyClick(Qt.Key_Return);
        verify(select.expanded);
        keyClick(Qt.Key_Escape);
        verify(!select.expanded);
        verify(side.open, "the panel stays");
        verify(select.activeFocus);
        compare(chosenDevices, []);
        keyClick(Qt.Key_Escape);
        verify(!findChild(controls, "sound").open, "the next leaves the level");
        verify(control("soundTile").activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!side.open, "and the one after closes the panel");
    }

    function test_escape_closes_a_list_a_pointer_opened_then_the_level_and_only_then_the_panel() {
        giveSound(controls);
        showLevel("sound");
        const select = inSound("inputDevice");
        mouseClick(findChild(select, "box"));
        verify(select.expanded);
        verify(!select.activeFocus, "a press gives no focus");
        keyClick(Qt.Key_Escape);
        verify(!select.expanded, "Escape folds the list first");
        verify(side.open, "the panel stays");
        keyClick(Qt.Key_Escape);
        verify(!findChild(controls, "sound").open, "a second leaves the level");
        verify(side.open);
        keyClick(Qt.Key_Escape);
        verify(!side.open, "a third, on its tile, closes the panel");
    }

    function test_the_selects_list_closes_with_the_panel() {
        giveSound(controls);
        showLevel("sound");
        keyClick(Qt.Key_Return);
        verify(inSound("outputDevice").expanded);
        side.close();
        verify(!side.open);
        verify(!inSound("outputDevice").expanded);
        side.show(0);
        verify(!inSound("outputDevice").expanded, "and stays collapsed when it comes back");
    }

    function test_the_selects_list_floats_in_the_panels_window_over_the_panel_and_follows_its_scroller() {
        giveSound(controls);
        scene.height = 300;
        const scroller = showLevel("sound");
        const select = inSound("inputDevice");
        select.forceActiveFocus();
        keyClick(Qt.Key_Return);
        const list = findChild(select, "list");
        const floats = findChild(side, "floats");
        compare(list.parent, floats, "in the panel");
        const holder = floats.parent.children;
        verify(Array.from(holder).indexOf(named("tip")) > Array.from(holder).indexOf(floats) && named("tip").z >= floats.z, "under its tip");
        verify(Array.from(holder).indexOf(floats) > Array.from(holder).indexOf(findChild(side, "sheets")), "over its sheets");
        const panel = side.mapToItem(null, 0, 0, side.width, side.height);
        const at = list.mapToItem(null, 0, 0, list.width, list.height);
        verify(at.x >= panel.x && at.x + at.width <= panel.x + panel.width, "within the panel's width");
        verify(at.y >= 0 && at.y + at.height <= side.Window.window.height, "within the window's height");
        const box = findChild(select, "box");
        // space-xs between the field and the list, on whichever side it floats; Placement rounds.
        const gap = () => {
            const field = box.mapToItem(null, 0, 0, box.width, box.height);
            const top = list.mapToItem(null, 0, 0).y;
            return list.side === "below" ? top - field.y - field.height : field.y - top - list.height;
        };
        fuzzyCompare(gap(), Tokens.spaceXs, 1, "space-xs from its field");
        verify(scroller.contentY > 0, "the focus scrolled the level");
        const before = list.y;
        scroller.contentY = 0;
        verify(list.y !== before, "the list moves with the view");
        fuzzyCompare(gap(), Tokens.spaceXs, 1, "and keeps to its field");
        verify(select.expanded);
    }

    function test_a_word_leads_to_its_place_in_the_controls() {
        giveNetworks(controls);
        compare(controls.places.sound, findChild(side, "sound"));
        compare(controls.places.connections, findChild(side, "network"), "offline to the level of netz");
        compare(controls.places.doNotDisturb, findChild(side, "quiet"), "nicht stören to its level");
        compare(controls.places.battery, findChild(side, "session"), "without a battery the level of the session");
        giveBattery(controls);
        compare(controls.places.battery, findChild(side, "battery"), "with one its level");
    }

    function test_revealing_a_place_after_a_pointer_open_shows_no_ring_on_its_control_until_a_key() {
        const place = controls.places.doNotDisturb;
        const toggle = control("doNotDisturb");
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(place);
        verify(toggle.activeFocus, "the focus is on the switch all the same");
        compare(ringsShowing(toggle), 0, "no ring and so no tip");
        keyClick(Qt.Key_Tab);
        compare(ringsShowing(scene), 1, "the keyboard brings the ring");
    }

    function test_revealing_a_place_after_a_keyboard_open_shows_the_ring_on_its_control_at_once() {
        const place = controls.places.doNotDisturb;
        const toggle = control("doNotDisturb");
        side.show(0);
        side.reveal(place);
        verify(toggle.activeFocus);
        compare(ringsShowing(toggle), 1);
    }

    function test_a_second_pointer_open_of_a_place_after_closing_shows_no_ring_either() {
        const place = controls.places.doNotDisturb;
        const toggle = control("doNotDisturb");
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(place);
        side.close();
        tryVerify(() => !side.open);
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(place);
        compare(ringsShowing(toggle), 0);
    }

    function test_revealing_a_place_puts_the_focus_on_its_first_control() {
        giveSound(controls);
        giveNetworks(controls);
        scene.height = 360;
        side.show(0);
        side.reveal(controls.places.connections);
        verify(control("wifiSwitch").activeFocus, "the level of netz, on its switch");
        side.reveal(controls.places.sound);
        verify(inSound("outputDevice").activeFocus, "the level of ton, on its output");
    }

    // The words "akku …" lead to the level that holds the energy profile, with the focus on it.
    function test_revealing_the_battery_opens_the_level_with_the_energy_profile_in_focus() {
        side.show(0);
        side.reveal(controls.places.battery);
        verify(findChild(controls, "session").open, "without a battery, sitzung");
        verify(control("powerProfile").activeFocus);
        side.close();
        tryVerify(() => !side.open);
        giveBattery(controls);
        side.show(0);
        side.reveal(controls.places.battery);
        verify(findChild(controls, "battery").open, "with one, akku");
        verify(findChild(controls, "batteryProfile").activeFocus);
    }

    function test_revealing_nicht_stoeren_opens_its_level_with_the_focus_on_its_switch() {
        side.show(0);
        side.reveal(controls.places.doNotDisturb);
        verify(findChild(controls, "quiet").open, "its level stands");
        verify(control("doNotDisturb").activeFocus, "the switch first");
    }

    function test_revealing_a_place_that_is_not_there_leaves_the_view_at_the_top() {
        side.show(0);
        side.reveal(controls.places.connections);
        compare(findChild(side, "scroller").contentY, 0);
    }

    function test_a_long_device_name_is_cut_in_its_select_and_in_its_row() {
        const sound = giveSound(controls);
        sound.speakers.description = "Navi 21/23 HDMI/DP Audio Controller Digital Stereo (HDMI 3)".repeat(Math.ceil(Tokens.tileUnit / 40));
        showSettled(0);
        const select = control("outputDevice");
        verify(findChild(select, "chosen").truncated, "in the select");
        mouseClick(findChild(select, "box"));
        waitForRendering(side);
        verify(findChild(optionRows(select)[0], "label").truncated, "in its row");
    }

    function test_a_cut_network_name_in_netz_shows_whole_in_a_tip_under_the_pointer_and_for_keyboard_focus() {
        const long = "the guest network of the house by the lake, second floor, room two";
        const networks = giveNetworks(controls);
        networks.office.name = long;
        showLevel("network");
        verify(control("wifiSwitch").activeFocus);
        const office = findChild(rowsOf("networkRows")[1], "label");
        verify(office.truncated);
        compare(tipOver(office), long, "a resting pointer");
        compare(tipOver(findChild(rowsOf("networkRows")[0], "label")), "", "Home fits");
        mouseMove(scene, 1, 1);
        Tips.hide();
        keyClick(Qt.Key_Down);
        compare(Tips.target, null);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        verify(rowsOf("networkRows")[1].activeFocus);
        compare(Tips.target, office, "keyboard focus shows it at once");
        compare(Tips.text, long);
    }

    function test_a_cut_device_name_shows_whole_in_a_tip_over_the_select_and_over_its_option_and_scrolling_hides_it() {
        const long = "Navi 21/23 HDMI/DP Audio Controller Digital Stereo (HDMI 3) of the monitor on the left";
        giveSound(controls).speakers.description = long;
        const level = showLevel("sound");
        const select = inSound("outputDevice");
        const chosen = findChild(select, "chosen");
        compare(tipOver(chosen), long, "over the select");
        compare(findChild(named("tip"), "words").text, long, "drawn in the panel");
        level.contentY = 1;
        compare(Tips.target, null, "scrolling hides it");
        level.contentY = 0;
        mouseClick(findChild(select, "box"));
        waitForRendering(side);
        const options = optionRows(select);
        compare(tipOver(findChild(options[0], "label")), long, "over its option");
        compare(tipOver(findChild(options[1], "label")), "", "Headphones fits");
        compare(tipOver(chosen), "", "none over the box while its list is open");
    }

    function test_keyboard_focus_on_a_select_shows_its_cut_choice_at_once_and_its_options_and_pointer_focus_show_none() {
        const long = "Navi 21/23 HDMI/DP Audio Controller Digital Stereo (HDMI 3) of the monitor on the left";
        giveSound(controls).speakers.description = long;
        showLevel("sound");
        const select = inSound("outputDevice");
        verify(select.activeFocus, "the first control, from the keyboard");
        compare(Tips.target, findChild(select, "chosen"));
        compare(Tips.text, long);
        inSound("back").forceActiveFocus();
        compare(Tips.target, null, "the focus leaving takes it away");
        select.forceActiveFocus();
        compare(Tips.target, findChild(select, "chosen"), "and coming back by keyboard brings it again");
        keyClick(Qt.Key_Return);
        verify(select.expanded);
        const cut = findChild(optionRows(select)[0], "label");
        compare(Tips.target, cut, "open, the focused option shows its cut words");
        keyClick(Qt.Key_Down);
        compare(Tips.target, null, "Headphones fits");
        keyClick(Qt.Key_Escape);
        side.close();
        tryVerify(() => !side.open);
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(findChild(controls, "sound"));
        verify(select.activeFocus);
        compare(Tips.target, null, "focus a pointer gave shows none");
    }

    function test_the_cut_words_of_a_row_show_whole_in_a_tip_and_keyboard_focus_on_its_control_shows_none() {
        const long = "how long nobody and nothing may disturb, from a moment to tomorrow";
        showLevel("quiet");
        const length = control("quietLength");
        const words = findChild(rowOf(length), "words");
        compare(tipOver(words), "", "dauer fits");
        rowOf(length).label = long;
        waitForRendering(side);
        compare(tipOver(words), long);
        mouseMove(scene, 1, 1);
        Tips.hide();
        length.forceActiveFocus();
        compare(Tips.target, null);
    }

    // bluetooth (states.md:334–339): with an adapter, its tile says how Bluetooth stands.
    function test_the_bluetooth_tile_stands_with_an_adapter_and_says_funk_gesperrt_aus_the_device_n_verbunden_or_an() {
        showSettled(0);
        const tile = control("bluetoothTile");
        verify(!tile.visible, "without an adapter");
        const bluetooth = giveBluetooth(controls);
        verify(tile.visible);
        compare(tile.name, "bluetooth");
        compare(tile.glyph, "bluetooth");
        compare(stateOf("bluetoothTile"), "Headphones", "the one device connected");
        compare(tile.Accessible.name, "bluetooth, Headphones");
        bluetooth.speaker.connected = true;
        compare(stateOf("bluetoothTile"), "2 verbunden", "how many, with more than one");
        bluetooth.speaker.connected = false;
        bluetooth.headphones.connected = false;
        compare(stateOf("bluetoothTile"), "an", "on, with none connected");
        bluetooth.headphones.connected = true;
        bluetooth.adapter.enabled = false;
        compare(stateOf("bluetoothTile"), "aus", "off, before the devices");
        bluetooth.adapter.state = Controls.Blocked;
        compare(stateOf("bluetoothTile"), "funk gesperrt", "blocked, before off");
        compare(tile.Accessible.name, "bluetooth, funk gesperrt");
        controls.bluetooth = null;
        verify(!tile.visible, "the adapter gone");
    }

    // The level of bluetooth (states.md:328–330, :367–396): the back row, then its switch, which takes the focus.
    function test_the_bluetooth_level_starts_with_its_switch_which_takes_the_focus_and_switches_the_adapter() {
        const bluetooth = giveBluetooth(controls);
        showSettled(0);
        control("bluetoothTile").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        const level = findChild(controls, "bluetooth");
        verify(level.open);
        const back = findChild(level, "back");
        compare(back.text, "zurück · bluetooth");
        const toggle = control("bluetoothSwitch");
        verify(toggle instanceof Toggle, "a toggle switch, which acts at once");
        verify(toggle.activeFocus, "the focus on it at once");
        compare(toggle.label, "bluetooth");
        verify(toggle.checked, "on, as the adapter is");
        waitForFrame(side);
        compare(toggle.mapToItem(level, 0, 0).y, back.mapToItem(level, 0, 0).y + back.height + Tokens.spaceM, "first after the back row");
        keyClick(Qt.Key_Space);
        compare(bluetoothSwitches, [false]);
        verify(!bluetooth.adapter.enabled);
        verify(!toggle.checked);
        verify(!control("deviceRows").visible, "off, no devices");
        bluetooth.adapter.enabled = true;
        verify(toggle.checked, "a change from elsewhere shows");
        verify(control("deviceRows").visible);
        bluetoothTakes = false;
        keyClick(Qt.Key_Space);
        compare(bluetoothSwitches, [false, false]);
        verify(toggle.checked, "a switch the system did not take springs back");
    }

    function test_a_blocked_adapter_greys_the_bluetooth_switch_which_says_why() {
        const bluetooth = giveBluetooth(controls);
        bluetooth.adapter.enabled = false;
        bluetooth.adapter.state = Controls.Blocked;
        showLevel("bluetooth");
        const toggle = control("bluetoothSwitch");
        verify(toggle.disabled);
        verify(findChild(toggle, "why").visible);
        compare(findChild(toggle, "why").text, "funk gesperrt");
        toggle.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(bluetoothSwitches, []);
        verify(!toggle.checked);
    }

    function test_while_bluetooth_is_on_the_paired_devices_stand_right_below_its_switch_with_their_state_and_battery() {
        const bluetooth = giveBluetooth(controls);
        const level = showLevel("bluetooth");
        const toggle = control("bluetoothSwitch");
        const list = control("deviceRows");
        compare(list.mapToItem(level, 0, 0).y, toggle.mapToItem(level, 0, 0).y + toggle.height + Tokens.spaceM, "directly below the switch, without a heading");
        const rows = rowsOf("deviceRows");
        compare(rows.map(row => row.text), ["Headphones", "Speaker", "Mouse", "neues gerät koppeln"]);
        compare(rows.map(row => row.kind), ["item", "item", "item", "item"], "no option to choose one of");
        const states = rows.slice(0, 3).map(row => findChild(row, "state"));
        compare(states.map(tag => tag.word), ["verbunden", "getrennt", "getrennt"]);
        compare(states.map(tag => tag.status), ["info", "", ""]);
        compare(rows[0].Accessible.name, "Headphones, verbunden, akku 80%");
        const battery = findChild(rows[0], "battery");
        verify(battery.visible);
        compare(battery.text, "80%");
        compare(battery.font.features, Typeface.tabular, "in tabular figures");
        compare(battery.font.weight, Tokens.fontWeightMedium, "a number to read as data");
        verify(!findChild(rows[1], "battery").visible, "where the device tells none");
        const end = findChild(rows[0], "end");
        compare(end.x + end.width, rows[0].width, "state and battery at the row's end");
        bluetooth.adapter.enabled = false;
        verify(!list.visible, "off, the devices are gone");
    }

    function test_with_more_than_five_devices_five_stand_connected_first_and_alle_geräte_opens_all_in_place() {
        giveBluetooth(controls);
        givePairedDevices(controls, 7);
        const level = showLevel("bluetooth");
        compare(rowsOf("deviceRows").map(row => row.text), ["Headphones", "Device 7", "Speaker", "Mouse", "Device 4", "alle geräte …", "neues gerät koppeln"]);
        verify(control("allDevices").opensLevel, "its chevron says it goes on");
        verify(!control("bluetoothDevices").open, "no list of all yet");
        mouseClick(control("allDevices"));
        const all = control("bluetoothDevices");
        verify(all.open);
        compare(rowsOf("bluetoothDevices").map(row => row.text), ["zurück · geräte", "Headphones", "Speaker", "Mouse", "Device 4", "Device 5", "Device 6", "Device 7", "neues gerät koppeln"]);
        verify(!control("deviceRows").visible && !control("bluetoothSwitch").visible, "in place of the level's rows");
        verify(findChild(level, "back").visible, "under the level's own back row");
        verify(rowsOf("bluetoothDevices")[1].activeFocus, "the focus on the first device");
        keyClick(Qt.Key_Escape);
        verify(!all.open);
        verify(control("allDevices").activeFocus, "back on the row that opened it");
        verify(level.open);
    }

    // `.rk-rows` and `.rk-in-back` have no room before or after (rekta.css:98–99, :1311–1315): the rows, the switch, the
    // back rows and the list of all start at the content's edge, and the rows end at it.
    function test_the_rows_of_netz_and_bluetooth_and_their_lists_of_all_stand_at_the_contents_edges_data() {
        return [
            { tag: "netz", level: "network", toggle: "wifiSwitch", list: "networkRows", opener: "allNetworks", all: "networks" },
            { tag: "bluetooth", level: "bluetooth", toggle: "bluetoothSwitch", list: "deviceRows", opener: "allDevices", all: "bluetoothDevices" }
        ];
    }

    function test_the_rows_of_netz_and_bluetooth_and_their_lists_of_all_stand_at_the_contents_edges(data) {
        giveNetworks(controls);
        giveBluetooth(controls);
        givePairedDevices(controls, 7);
        const level = showLevel(data.level);
        const ground = findChild(side, "ground");
        const left = item => item.mapToItem(ground, 0, 0).x;
        const right = item => item.mapToItem(ground, item.width, 0).x;
        const reach = Geometry.focusRingReach;
        const contentLeft = Tokens.spaceM + reach;
        const contentRight = Tokens.spaceM + side.contentWidth - reach;
        const back = findChild(level, "back");
        compare(left(back), contentLeft);
        compare(left(control(data.toggle)), contentLeft, "the switch");
        for (const row of rowsOf(data.list)) {
            compare(left(findChild(row, "label")), contentLeft, `${row.text}: its words at the edge`);
            compare(right(row), contentRight, `${row.text}: to the edge`);
        }
        mouseClick(control(data.opener));
        waitForFrame(side);
        const [allBack, ...allRows] = rowsOf(data.all);
        compare(left(findChild(allBack, "chevron")), left(findChild(back, "chevron")), "the back row of the list of all, its chevron under the level's");
        for (const row of allRows)
            compare(left(findChild(row, "label")), contentLeft, `${row.text} in the list of all: its words at the edge`);
    }

    function test_up_to_five_devices_have_no_alle_geräte_row() {
        giveBluetooth(controls);
        givePairedDevices(controls, 5);
        showLevel("bluetooth");
        compare(rowsOf("deviceRows").length, 6, "five devices and neues gerät koppeln");
        verify(!control("allDevices").visible);
    }

    // A connection that fails shows the state from before, as Quickshell reports no cause.
    function test_a_press_connects_or_disconnects_and_a_device_on_its_way_takes_no_press() {
        const bluetooth = giveBluetooth(controls);
        showLevel("bluetooth");
        const row = index => rowsOf("deviceRows")[index];
        const tagOf = index => findChild(row(index), "state");
        mouseClick(row(1));
        compare(bluetooth.speaker.calls, ["connect"]);
        verify(findChild(controls, "bluetooth").open, "the level stays");
        compare(tagOf(1).word, "wartet");
        compare(tagOf(1).status, "warning");
        mouseClick(row(1));
        compare(bluetooth.speaker.calls, ["connect"], "one on its way waits for the answer");
        bluetooth.speaker.connected = true;
        bluetooth.speaker.state = Controls.Connected;
        compare(tagOf(1).word, "verbunden");
        compare(tagOf(1).status, "info");
        compare(stateOf("bluetoothTile"), "2 verbunden", "the tile follows");
        waitForFrame(side);
        mouseClick(row(0));
        compare(bluetooth.headphones.calls, ["disconnect"]);
        compare(tagOf(0).word, "wartet");
        bluetooth.headphones.state = Controls.Connected;
        compare(tagOf(0).word, "verbunden", "a disconnection that fails shows the state from before");
        mouseClick(row(2));
        compare(bluetooth.mouse.calls, ["connect"]);
        bluetooth.mouse.state = Controls.Disconnected;
        compare(tagOf(2).word, "getrennt", "so does a connection that fails");
        bluetooth.mouse.pairing = true;
        compare(tagOf(2).word, "wartet", "pairing waits too");
        mouseClick(row(2));
        compare(bluetooth.mouse.calls, ["connect"], "and takes no press either");
    }

    // The host closes the panel and opens System Settings on pairingAsked: the shell has no BlueZ agent.
    function test_neues_gerät_koppeln_stands_last_and_asks_for_system_settings_to_pair_a_device() {
        giveBluetooth(controls);
        givePairedDevices(controls, 7);
        showLevel("bluetooth");
        const pair = control("pairDevice");
        compare(rowsOf("deviceRows").slice(-1)[0], pair, "the last row, after alle geräte …");
        mouseClick(pair);
        compare(pairingAsked, 1);
        mouseClick(control("allDevices"));
        waitForFrame(side);
        const inAll = control("pairDeviceInAll");
        compare(rowsOf("bluetoothDevices").slice(-1)[0], inAll, "and last in the list of all");
        mouseClick(inAll);
        compare(pairingAsked, 2);
    }

    function test_bluetooth_works_from_the_keyboard() {
        const bluetooth = giveBluetooth(controls);
        showSettled(0);
        control("bluetoothTile").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(control("bluetoothSwitch").activeFocus);
        keyClick(Qt.Key_Down);
        verify(rowsOf("deviceRows")[0].activeFocus, "↓ from the switch to the first device");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(bluetooth.speaker.calls, ["connect"], "Enter connects");
        verify(rowsOf("deviceRows")[1].activeFocus, "the focus stays");
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Space);
        compare(bluetooth.headphones.calls, ["disconnect"], "Space too");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Tab);
        verify(control("pairDevice").activeFocus, "Tab to neues gerät koppeln");
        keyClick(Qt.Key_Return);
        compare(pairingAsked, 1);
        keyClick(Qt.Key_Left);
        verify(!findChild(controls, "bluetooth").open, "← goes back");
        verify(control("bluetoothTile").activeFocus, "to the tile");
        verify(side.open);
    }

    // Qt leaves the focus on a hidden item: a row that hides while it holds the focus hands it on.
    function test_bluetooth_off_from_elsewhere_closes_the_list_of_all_devices_and_hands_the_focus_to_the_switch() {
        giveBluetooth(controls);
        givePairedDevices(controls, 7);
        showLevel("bluetooth");
        mouseClick(control("allDevices"));
        const all = control("bluetoothDevices");
        verify(rowsOf("bluetoothDevices")[1].activeFocus);
        controls.bluetooth.enabled = false;
        verify(!all.open, "the list of all closes");
        tryVerify(() => control("bluetoothSwitch").activeFocus, 1000, "the focus on the switch, not on a hidden row");
        verify(findChild(controls, "bluetooth").open, "the level stays");
    }

    // The devices are built anew when one connects, the connected first; the focus on one goes back into the level.
    function test_a_focused_device_row_that_is_built_anew_leaves_the_focus_in_the_level() {
        const bluetooth = giveBluetooth(controls);
        const level = showLevel("bluetooth");
        rowsOf("deviceRows")[2].forceActiveFocus(Qt.TabFocusReason);
        bluetooth.mouse.connected = true;
        compare(rowsOf("deviceRows").map(row => row.text).slice(0, 3), ["Headphones", "Mouse", "Speaker"], "connected first");
        tryVerify(() => level.isMine(side.Window.activeFocusItem) && side.Window.activeFocusItem.visible, 1000, "the focus in the level");
        keyClick(Qt.Key_Escape);
        verify(!level.open, "so Escape leaves the level");
        verify(side.open, "and not the panel");
    }

    function test_without_an_adapter_the_bluetooth_tile_and_its_switch_are_gone() {
        giveBluetooth(controls);
        showLevel("bluetooth");
        verify(control("bluetoothSwitch").visible);
        controls.bluetooth = null;
        controls.bluetoothDevices = [];
        verify(!control("bluetoothTile").visible, "no tile");
        verify(!control("bluetoothSwitch").visible, "and no switch that would act on nothing");
    }

    function test_a_long_device_name_is_cut_before_its_state() {
        const bluetooth = giveBluetooth(controls);
        bluetooth.headphones.name = "Navi 21/23 HDMI/DP Audio Controller Digital Stereo Headphones of the guest room";
        showLevel("bluetooth");
        const row = rowsOf("deviceRows")[0];
        const label = findChild(row, "label");
        verify(label.truncated);
        compare(label.x + label.width, findChild(row, "end").x - Tokens.spaceS);
    }

    // netz (states.md:334–339): with a wireless or a wired device, its tile says how the network stands.
    function test_the_netz_tile_stands_with_a_wireless_or_a_wired_device_and_is_gone_without_both() {
        showSettled(0);
        const tile = control("networkTile");
        verify(!tile.visible, "without a network device");
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        verify(tile.visible, "with a cable alone");
        controls.wiredDevice = null;
        verify(!tile.visible);
        giveNetworks(controls);
        verify(tile.visible, "with wireless alone");
        compare(tile.name, "netz");
        compare(tile.glyph, "wireless");
    }

    function test_the_netz_tile_says_wartet_the_joined_network_kabel_aus_or_getrennt() {
        const networks = giveNetworks(controls);
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        showSettled(0);
        const tile = control("networkTile");
        compare(stateOf("networkTile"), "Home", "the joined network, before the cable");
        compare(tile.Accessible.name, "netz, Home");
        networks.office.stateChanging = true;
        compare(stateOf("networkTile"), "wartet", "on its way, before all else");
        networks.office.stateChanging = false;
        networks.home.connected = false;
        compare(stateOf("networkTile"), "kabel", "without a joined network, the cable");
        controls.networking.wifiEnabled = false;
        compare(stateOf("networkTile"), "kabel", "the cable, before wireless off");
        controls.wiredDevice.connected = false;
        compare(stateOf("networkTile"), "aus", "wireless off");
        compare(tile.Accessible.name, "netz, aus");
        controls.networking.wifiEnabled = true;
        compare(stateOf("networkTile"), "getrennt", "on, with nothing joined");
        controls.networking.wifiEnabled = false;
        controls.wifiDevice = null;
        compare(stateOf("networkTile"), "getrennt", "aus speaks of the wireless switch: with a cable alone it is getrennt");
    }

    // The level of netz (states.md:328–330, :367–396): the back row, then the wlan switch, which takes the focus.
    function test_the_netz_level_starts_with_the_wlan_switch_which_takes_the_focus_and_switches_wireless() {
        giveNetworks(controls);
        showSettled(0);
        control("networkTile").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        const level = findChild(controls, "network");
        verify(level.open);
        const back = findChild(level, "back");
        compare(back.text, "zurück · netz");
        const toggle = control("wifiSwitch");
        verify(toggle instanceof Toggle, "a toggle switch, which acts at once");
        verify(toggle.activeFocus, "the focus on it at once");
        compare(toggle.label, "wlan");
        verify(toggle.checked);
        waitForFrame(side);
        compare(toggle.mapToItem(level, 0, 0).y, back.mapToItem(level, 0, 0).y + back.height + Tokens.spaceM, "first after the back row");
        mouseClick(toggle);
        compare(wifiSwitches, [false]);
        verify(!toggle.checked);
        verify(!control("networkRows").visible, "without wireless there are no networks");
        wifiTakes = false;
        mouseClick(toggle);
        compare(wifiSwitches, [false, true]);
        verify(!toggle.checked, "a switch the system did not take springs back");
        controls.networking.wifiEnabled = true;
        verify(toggle.checked, "a change from elsewhere shows");
        verify(control("networkRows").visible);
    }

    function test_a_blocked_radio_greys_the_wlan_switch_which_says_why() {
        giveNetworks(controls);
        controls.networking.wifiHardwareEnabled = false;
        showLevel("network");
        const toggle = control("wifiSwitch");
        verify(toggle.disabled);
        compare(toggle.disabledReason, "funk gesperrt");
        verify(findChild(toggle, "why").visible);
        mouseClick(toggle);
        compare(wifiSwitches, []);
    }

    // Up to five networks stand right below the switch; all of them are a list chosen in place (states.md:300–311).
    function test_with_eight_networks_the_five_strongest_stand_below_the_switch_and_alle_netze_opens_all_in_place() {
        giveNetworks(controls);
        const level = showLevel("network");
        const toggle = control("wifiSwitch");
        const list = control("networkRows");
        compare(list.mapToItem(level, 0, 0).y, toggle.mapToItem(level, 0, 0).y + toggle.height + Tokens.spaceM, "directly below the switch, without a heading");
        compare(rowsOf("networkRows").map(row => row.text), ["Home", "Office", "Guest", "Neighbour", "Library", "alle netze …"]);
        verify(control("allNetworks").opensLevel, "its chevron says it goes on");
        verify(!control("networks").open, "no list of all yet");
        mouseClick(control("allNetworks"));
        const all = control("networks");
        verify(all.open);
        compare(rowsOf("networks").map(row => row.text), ["zurück · netze", "Home", "Office", "Guest", "Neighbour", "Library", "Cafe", "Shop", "Hotel"]);
        verify(!list.visible && !toggle.visible, "in place of the level's rows");
        const back = findChild(level, "back");
        verify(back.visible, "under the level's own back row");
        waitForFrame(side);
        compare(all.mapToItem(level, 0, 0).y, back.mapToItem(level, 0, 0).y + back.height + Tokens.spaceM, "where the switch stood");
        verify(rowsOf("networks")[1].activeFocus, "the focus on the first network");
        keyClick(Qt.Key_Escape);
        verify(!all.open);
        verify(control("allNetworks").activeFocus, "back on the row that opened it");
        verify(level.open);
    }

    function test_up_to_five_networks_have_no_alle_netze_row() {
        const networks = giveNetworks(controls);
        networks.device.networks.values = [networks.home, networks.office, networks.guest, networks.neighbour, networks.library];
        showLevel("network");
        compare(rowsOf("networkRows").length, 5);
        verify(!control("allNetworks").visible);
    }

    function test_the_list_of_all_networks_is_closed_when_the_level_opens_again() {
        giveNetworks(controls);
        const level = showLevel("network");
        mouseClick(control("allNetworks"));
        verify(control("networks").open);
        level.leave();
        side.reveal(level);
        verify(!control("networks").open, "the level opens on its own rows");
        verify(control("wifiSwitch").activeFocus);
    }

    function test_a_list_of_all_without_rows_puts_the_focus_on_its_back_row() {
        const networks = giveNetworks(controls);
        showLevel("network");
        networks.device.networks.values = [];
        waitForRendering(side);
        const all = control("networks");
        compare(all.rows().length, 0, "premise: no row besides the back row");
        all.show(control("wifiSwitch"));
        verify(all.open);
        verify(findChild(all, "back").activeFocus, "the back row takes the focus");
    }

    function test_the_list_of_all_networks_comes_in_from_the_trailing_edge_and_the_rows_come_back_from_the_leading_edge() {
        giveNetworks(controls);
        const level = showLevel("network");
        Prefs.motion = "on";
        const parts = findChild(level, "parts");
        const shift = findChild(parts, "shift");
        compare(shift.x, 0, "the rows stand at first");
        mouseClick(control("allNetworks"));
        verify(control("networks").open);
        compare(shift.x, Tokens.slideDistance, "forward, from the trailing edge");
        verify(findChild(parts, "holder").opacity < 1, "with a fade");
        tryCompare(shift, "x", 0, Tokens.durationModerate * 4);
        keyClick(Qt.Key_Escape);
        compare(shift.x, -Tokens.slideDistance, "back, from the leading edge");
        tryCompare(shift, "x", 0, Tokens.durationModerate * 4);
    }

    function test_revealing_nothing_scrolls_a_scrolled_facet_back_to_the_top() {
        giveSound(controls);
        scene.height = 360;
        showSettled(0);
        const scroller = named("scroller");
        scroller.contentY = 80;
        verify(scroller.contentY > 0, "premise: the facet is scrolled");
        side.reveal(null);
        compare(scroller.contentY, 0);
    }

    function test_a_network_row_tells_what_it_is_and_its_signal_in_percent() {
        giveNetworks(controls);
        showLevel("network");
        const rows = rowsOf("networkRows");
        compare(findChild(rows[0], "signal").text, "90%");
        verify(findChild(rows[0], "leave").visible, "the joined one can be left");
        verify(!findChild(rows[0], "kinds").visible, "the joined one needs no more words");
        compare(findChild(rows[1], "kinds").text, "gesichert · bekannt");
        compare(findChild(rows[2], "kinds").text, "");
        compare(findChild(rows[3], "kinds").text, "gesichert");
        verify(!findChild(rows[1], "leave").visible);
        compare(rows[1].Accessible.name, "Office, gesichert · bekannt, signal 70%");
    }

    // scanWanted: the system scans only while the networks show, the level of netz standing with wireless on.
    function test_the_scan_runs_only_while_the_level_of_netz_stands_with_wireless_on() {
        giveNetworks(controls);
        showSettled(0);
        compare(scans, [], "not for the tile alone");
        const tile = control("networkTile");
        tile.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(scans, [true], "the level opens with wireless on");
        waitForFrame(side);
        mouseClick(control("allNetworks"));
        verify(control("networks").open);
        compare(scans, [true], "the list of all goes on with the same scan");
        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_Escape);
        verify(tile.activeFocus);
        compare(scans, [true, false], "closing the level stops it");
        keyClick(Qt.Key_Return);
        compare(scans, [true, false, true]);
        controls.networking.wifiEnabled = false;
        compare(scans, [true, false, true, false], "wlan off stops it");
        controls.networking.wifiEnabled = true;
        compare(scans, [true, false, true, false, true], "wlan on starts it again while the level stands");
        const device = controls.wifiDevice;
        controls.wifiDevice = null;
        compare(scans, [true, false, true, false, true, false], "the wireless device gone stops it");
        controls.wifiDevice = device;
        compare(scans.length, 7);
        side.close();
        tryVerify(() => !side.visible);
        compare(scans, [true, false, true, false, true, false, true, false], "closing the panel stops it");
        controls.networking.wifiEnabled = false;
        showLevel("network");
        compare(scans.length, 8, "a level opened with wireless off scans for nothing");
    }

    function test_the_networks_keep_their_order_while_the_list_shows_though_the_signal_moves() {
        const networks = giveNetworks(controls);
        const level = showLevel("network");
        networks.shop.signalStrength = 0.95;
        compare(rowsOf("networkRows").map(row => row.text).slice(0, 2), ["Home", "Office"]);
        compare(findChild(rowsOf("networkRows")[0], "signal").text, "90%");
        level.leave();
        side.reveal(level);
        compare(rowsOf("networkRows")[0].text, "Shop", "closed and opened again it is ranked anew");
    }

    function test_a_known_or_open_network_joins_at_once() {
        const networks = giveNetworks(controls);
        showLevel("network");
        const rows = rowsOf("networkRows");
        mouseClick(rows[1]);
        compare(networks.office.calls, ["connect"]);
        compare(findChild(rows[1], "joining").word, "wartet");
        mouseClick(rows[1]);
        compare(networks.office.calls, ["connect"], "one on its way waits for the answer");
        mouseClick(rows[2]);
        compare(networks.guest.calls, ["connect"]);
        compare(joined, ["Office", "Guest"]);
        verify(!sheet().open);
    }

    function test_a_secured_unknown_network_asks_for_its_password_in_a_sheet_and_joins_with_it() {
        const networks = giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        verify(sheet().open);
        compare(sheet().title, "passwort für Neighbour");
        compare(networks.neighbour.calls, [], "nothing is joined before the password");
        const input = findChild(findChild(sheet(), "password"), "input");
        verify(input.activeFocus);
        compare(input.echoMode, TextInput.Password);
        typeText("secret");
        keyClick(Qt.Key_Return);
        compare(networks.neighbour.calls, ["psk secret"]);
        compare(passwordsSent, ["secret"]);
        verify(!sheet().open);
        compare(findChild(findChild(sheet(), "password"), "input").text, "", "the password is not kept");
        verify(rowsOf("networkRows")[3].activeFocus, "the focus goes back to the row");
    }

    function test_the_tip_of_the_password_sheets_close_button_is_drawn_over_the_sheet() {
        giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        verify(sheet().open);
        const close = findChild(sheet(), "close");
        KeyboardHand.led();
        close.forceActiveFocus();
        const tip = named("tip");
        verify(tip.visible);
        compare(findChild(tip, "words").text, close.label);
        verify(drawnAsInk(tip), "over the sheet");
    }

    function test_an_empty_password_is_refused_at_the_field_and_escape_leaves_the_sheet_alone_of_the_panel() {
        const networks = giveNetworks(controls);
        const refused = createTemporaryObject(spyComponent, testCase, { target: controls, signalName: "refused" });
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        keyClick(Qt.Key_Return);
        compare(refused.count, 1);
        verify(sheet().open);
        compare(findChild(sheet(), "password").error, "passwort fehlt");
        Prefs.motion = "on";
        for (const again of ["again", "and again"]) {
            keyClick(Qt.Key_Return);
            verify(findChild(sheet(), "wave").running, `sent empty ${again}, it waves`);
            tryVerify(() => !findChild(sheet(), "wave").running, 5000);
        }
        Prefs.motion = "off";
        typeText("x");
        compare(findChild(sheet(), "password").error, "");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        verify(sheet().open, "typed input is asked about before it goes");
        verify(sheet().asking);
        compare(findChild(sheet(), "keep").text, "weiter bearbeiten");
        compare(findChild(sheet(), "discard").text, "änderungen verwerfen");
        compare(sheet().askKicker, "ungespeichert");
        keyClick(Qt.Key_Escape);
        verify(!sheet().asking, "Escape while asking keeps editing");
        keyClick(Qt.Key_Escape);
        mouseClick(findChild(sheet(), "discard"));
        verify(!sheet().open, "discarding leaves the sheet");
        verify(side.open, "and the panel stays");
        verify(findChild(controls, "network").open, "and the level");
        compare(networks.neighbour.calls, []);
        compare(passwordsSent, []);
    }

    function test_an_untouched_password_sheet_leaves_without_asking() {
        giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        keyClick(Qt.Key_Escape);
        verify(!sheet().open);
        verify(side.open);
        verify(findChild(controls, "network").open);
    }

    function test_the_sheet_closes_when_its_network_goes() {
        const networks = giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        typeText("pw");
        networks.device.networks.values = networks.device.networks.values.filter(network => network !== networks.neighbour);
        tryVerify(() => !sheet().open);
        compare(passwordsSent, []);
    }

    function test_the_sheet_goes_with_the_panel() {
        giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[3]);
        verify(sheet().open);
        side.close();
        tryVerify(() => !side.visible);
        tryVerify(() => !sheet().open);
    }

    // Qt hands the pointer handlers under a sheet's shading the press all the same.
    function test_a_press_on_the_password_sheet_or_its_shading_reaches_nothing_of_the_level_under_it() {
        const networks = giveNetworks(controls);
        const level = showLevel("network");
        for (const name of ["back row", "Office"]) {
            if (!sheet().open)
                mouseClick(rowsOf("networkRows")[3]);
            verify(sheet().open, name);
            const under = name === "Office" ? rowsOf("networkRows")[1] : findChild(level, "back");
            const at = under.mapToItem(scene, Tokens.spaceL, under.height / 2);
            mouseClick(scene, at.x, at.y);
            verify(level.open, `${name}: the level stays`);
        }
        compare(networks.office.calls, [], "Office was not pressed");
        compare(joined, []);
    }

    // A list built anew, as when a network comes, drops the rows it had; the focus on one goes back into the level.
    function test_a_focused_network_row_that_is_built_anew_leaves_the_focus_in_the_level() {
        const networks = giveNetworks(controls);
        const level = showLevel("network");
        rowsOf("networkRows")[1].forceActiveFocus(Qt.TabFocusReason);
        const near = createTemporaryObject(networkComponent, testCase, { name: "Near", signalStrength: 0.8, security: 3 });
        networks.device.networks.values = [...networks.device.networks.values, near];
        tryVerify(() => level.isMine(side.Window.activeFocusItem) && side.Window.activeFocusItem.visible, 1000, "the focus in the level");
        keyClick(Qt.Key_Escape);
        verify(!level.open, "so Escape leaves the level");
        verify(side.open, "and not the panel");
    }

    function test_a_failed_connection_says_why_in_its_row_until_the_next_attempt() {
        const networks = giveNetworks(controls);
        showLevel("network");
        mouseClick(rowsOf("networkRows")[1]);
        networks.office.stateChanging = false;
        networks.office.connectionFailed(Controls.WifiAuthTimeout);
        const failure = findChild(rowsOf("networkRows")[1], "failure");
        verify(failure.visible);
        compare(failure.word, "zeitüberschreitung");
        compare(failure.status, "error");
        verify(!findChild(rowsOf("networkRows")[1], "kinds").visible, "the cause takes the words' place");
        compare(rowsOf("networkRows")[1].Accessible.name, "Office, zeitüberschreitung, gesichert · bekannt, signal 70%");
        mouseClick(rowsOf("networkRows")[1]);
        verify(!failure.visible, "a new attempt clears it");
        networks.office.stateChanging = false;
        networks.office.connectionFailed(Controls.NoSecrets);
        compare(failure.word, "kein passwort");
        networks.office.stateChanging = false;
        networks.office.connectionFailed(99);
        compare(failure.word, "unbekannter fehler");
    }

    function test_the_joined_network_is_left_by_its_quiet_button_and_a_press_on_its_row_does_nothing() {
        const networks = giveNetworks(controls);
        showLevel("network");
        const home = rowsOf("networkRows")[0];
        const leave = findChild(home, "leave");
        compare(leave.variant, "quiet");
        mouseClick(home, 10, home.height / 2);
        compare(networks.home.calls, []);
        mouseClick(leave);
        compare(leaves, ["Home"]);
        compare(networks.home.calls, ["disconnect"]);
        compare(joined, []);
    }

    function test_the_network_list_works_from_the_keyboard() {
        const networks = giveNetworks(controls);
        showSettled(0);
        control("networkTile").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(control("wifiSwitch").activeFocus);
        keyClick(Qt.Key_Down);
        verify(rowsOf("networkRows")[0].activeFocus, "↓ from the switch to the first network");
        keyClick(Qt.Key_Down);
        verify(findChild(rowsOf("networkRows")[0], "leave").activeFocus, "the joined network's button comes before the next row");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(networks.office.calls, ["connect"], "Enter joins a known network");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        verify(rowsOf("networkRows")[4].activeFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        verify(control("networks").open, "alle netze … opens the list of all");
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Space);
        verify(sheet().open, "a secured unknown network asks for its password");
        compare(sheet().title, "passwort für Neighbour");
        typeText("pw");
        keyClick(Qt.Key_Return);
        compare(networks.neighbour.calls, ["psk pw"]);
        keyClick(Qt.Key_Escape);
        verify(!control("networks").open);
        verify(control("allNetworks").activeFocus, "back where it began");
    }

    function test_after_trennen_the_row_does_not_say_it_is_connecting_and_bluetooth_says_the_same_word() {
        const networks = giveNetworks(controls);
        const bluetooth = giveBluetooth(controls);
        showLevel("network");
        mouseClick(findChild(rowsOf("networkRows")[0], "leave"));
        compare(networks.home.calls, ["disconnect"]);
        compare(stateOf("networkTile"), "wartet");
        compare(findChild(rowsOf("networkRows")[0], "joining").word, "wartet");
        showLevel("bluetooth");
        bluetooth.speaker.connect();
        compare(findChild(rowsOf("deviceRows")[1], "state").word, "wartet");
    }

    function test_the_cause_for_a_lost_connection_is_not_the_word_for_an_idle_network() {
        const networks = giveNetworks(controls);
        showLevel("network");
        networks.home.connected = false;
        networks.home.connectionFailed(Controls.WifiClientDisconnected);
        compare(stateOf("networkTile"), "getrennt");
        const cause = findChild(rowsOf("networkRows").find(row => row.text === "Home"), "failure");
        compare(cause.word, "verbindung abgebrochen");
        verify(cause.word !== stateOf("networkTile"));
    }

    function test_an_empty_list_says_what_is_empty_while_the_scan_runs() {
        const networks = giveNetworks(controls);
        networks.device.networks.values = [];
        showLevel("network");
        const hint = control("noNetworks");
        verify(hint.visible);
        compare(hint.text, "keine netze gefunden, die suche läuft");
        compare(findChild(hint, "line"), null, "where the content would start, with no line");
        verify(control("networkRows").height > 0, "the list is not empty");
        compare(scans, [true]);
        networks.device.networks.values = [networks.home];
        waitForRendering(side);
        verify(!hint.visible, "the first network takes its place");
    }

    function test_networks_that_come_or_go_while_the_list_shows_leave_the_others_in_their_place() {
        const networks = giveNetworks(controls);
        showLevel("network");
        networks.shop.signalStrength = 0.95;
        const faraway = createTemporaryObject(networkComponent, testCase, { name: "Faraway", signalStrength: 0.05, security: 3 });
        const near = createTemporaryObject(networkComponent, testCase, { name: "Near", signalStrength: 0.8, security: 3 });
        networks.device.networks.values = [...networks.device.networks.values, faraway, near];
        compare(controls.ranked.map(network => network.name), ["Home", "Office", "Guest", "Neighbour", "Library", "Cafe", "Shop", "Hotel", "Near", "Faraway"]);
        networks.device.networks.values = networks.device.networks.values.filter(network => network !== networks.office);
        compare(controls.ranked.map(network => network.name).slice(0, 3), ["Home", "Guest", "Neighbour"], "a gone network drops out in place");
    }

    // Qt leaves the focus on a hidden item: a row that hides while it holds the focus hands it on.
    function test_wlan_off_from_elsewhere_closes_the_list_of_all_networks_and_hands_the_focus_to_the_switch() {
        giveNetworks(controls);
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        const level = showLevel("network");
        mouseClick(control("allNetworks"));
        const all = control("networks");
        verify(rowsOf("networks")[1].activeFocus);
        controls.networking.wifiEnabled = false;
        verify(!all.open, "the list of all closes");
        verify(!control("networkRows").visible, "the networks are gone");
        tryVerify(() => control("wifiSwitch").activeFocus, 1000, "the focus on the switch, not on a hidden row");
        verify(level.open, "the level stays");
        findChild(level, "back").forceActiveFocus(Qt.TabFocusReason);
        controls.networking.wifiEnabled = true;
        controls.networking.wifiEnabled = false;
        settleLater();
        verify(findChild(level, "back").activeFocus, "a focus that still shows stays");
        const opener = named("opener");
        opener.forceActiveFocus(Qt.TabFocusReason);
        opener.visible = false;
        controls.networking.wifiEnabled = true;
        controls.networking.wifiEnabled = false;
        settleLater();
        verify(opener.activeFocus, "a hidden focus outside the level is not the level's to move");
        opener.visible = true;
        controls.networking.wifiEnabled = true;
        rowsOf("networkRows")[1].forceActiveFocus(Qt.TabFocusReason);
        controls.wifiDevice = null;
        verify(!control("networkRows").visible && !control("wifiSwitch").visible, "the wireless device gone: no switch, no networks");
        tryVerify(() => findChild(level, "back").activeFocus, 1000, "the focus on the back row, the level's first control left");
    }

    // Another facet closed the level and left the focus where it was.
    function test_wlan_off_while_the_level_of_netz_is_closed_draws_no_focus_into_it() {
        giveNetworks(controls);
        const level = showLevel("network");
        rowsOf("networkRows")[1].forceActiveFocus(Qt.TabFocusReason);
        findChild(side, "pivot").select(1);
        verify(!level.open);
        controls.networking.wifiEnabled = false;
        settleLater();
        verify(!findChild(level, "back").activeFocus && !control("wifiSwitch").activeFocus, "the closed level takes no focus");
    }

    function test_kabel_stands_last_in_the_level_of_netz_with_its_state_as_a_status_word() {
        giveNetworks(controls);
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        const level = showLevel("network");
        const state = control("wiredState");
        const row = rowOf(state);
        const list = control("networkRows");
        compare(findChild(row, "words").text, "kabel");
        compare(row.mapToItem(level, 0, 0).y, list.mapToItem(level, 0, list.height).y + Tokens.spaceM, "below the networks");
        compare(state.word, "verbunden");
        compare(state.status, "info");
        controls.wiredDevice.connected = false;
        compare(state.word, "getrennt");
        controls.wiredDevice = null;
        verify(!row.visible, "without a wired device the row is gone");
    }

    function test_without_networkmanager_netz_has_no_tile_and_a_cable_alone_no_wlan_switch() {
        showSettled(0);
        verify(!control("networkTile").visible);
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        const level = showLevel("network");
        verify(!control("wifiSwitch").visible, "no wireless device, no switch");
        verify(!control("networkRows").visible);
        verify(findChild(level, "back").activeFocus, "the focus on the back row then");
    }

    // Each step up takes its key (rekta.js:2342–2347): none reaches what lies behind the panel; Escape on the tile
    // closes the panel, ← on it stays in the grid.
    function test_escape_left_and_the_back_rows_go_from_the_list_of_all_up_to_the_level_and_then_to_the_tile_data() {
        const areas = [
            { tag: "netz", tile: "networkTile", level: "network", opener: "allNetworks", all: "networks" },
            { tag: "bluetooth", tile: "bluetoothTile", level: "bluetooth", opener: "allDevices", all: "bluetoothDevices" }
        ];
        return areas.reduce((ways, area) => ways.concat(["Escape", "Left", "back"].map(way => Object.assign({}, area, { tag: `${area.tag} by ${way}`, way }))), []);
    }

    function test_escape_left_and_the_back_rows_go_from_the_list_of_all_up_to_the_level_and_then_to_the_tile(data) {
        giveNetworks(controls);
        giveBluetooth(controls);
        givePairedDevices(controls, 7);
        showSettled(0);
        const tile = control(data.tile);
        const level = findChild(controls, data.level);
        const all = control(data.all);
        tile.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        control(data.opener).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(all.open && level.open);
        const up = list => {
            if (data.way !== "back") {
                keyClick(data.way === "Escape" ? Qt.Key_Escape : Qt.Key_Left);
                return;
            }
            waitForFrame(side);
            mouseClick(findChild(list, "back"));
        };
        up(all);
        verify(!all.open, "first the list of all");
        verify(level.open, "the level stays");
        verify(control(data.opener).activeFocus, "the focus on the row that opened the list");
        up(level);
        verify(!level.open, "then the level");
        verify(tile.activeFocus, "the focus on its tile");
        compare(keysPast, [], "each key was taken on its way up");
        keyClick(data.way === "Left" ? Qt.Key_Left : Qt.Key_Escape);
        compare(keysPast, [], "and on the tile");
        if (data.way === "Left")
            verify(side.open && side.within(control("areas"), side.Window.activeFocusItem), "← on the tile is the grid's: the focus stays among the tiles");
        else
            verify(!side.open, "Escape on the tile closes the panel");
    }

    // "offline" leads to the level of netz, as the host's openAt does for the word and the banner's remedy.
    function test_offline_opens_the_level_of_netz_with_the_focus_on_wlan_and_without_a_network_device_the_top() {
        giveSound(controls);
        giveNetworks(controls);
        const level = findChild(controls, "network");
        compare(controls.places.connections, level);
        side.show(0);
        side.reveal(controls.places.connections);
        verify(level.open, "the level of netz stands");
        verify(control("wifiSwitch").activeFocus, "the focus on wlan");
        showLevel("sound");
        side.reveal(controls.places.connections);
        verify(!findChild(controls, "sound").open, "another level gives way first");
        verify(level.open);
        verify(control("wifiSwitch").activeFocus);
        controls.wifiDevice = null;
        compare(controls.places.connections, null, "without a network device there is no netz to open");
        side.reveal(controls.places.connections);
        verify(!level.open);
        compare(named("scroller").contentY, 0, "the facet at its top");
    }





    function test_a_row_has_its_words_at_the_start_and_its_control_at_the_end() {
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        showLevel("network");
        const toggle = control("wiredState");
        const row = rowOf(toggle);
        waitForRendering(side);
        const words = findChild(row, "words");
        compare(words.text, "kabel");
        compare(words.x, 0);
        compare(findChild(row, "holder").x, row.width - toggle.implicitWidth, "the control at the end");
        compare(row.height, Math.max(words.height, toggle.implicitHeight), "the height of its line");
        compare(findChild(rowOf(control("lock")), "holder").x, 0, "a row without words has its control at the start");
    }

    function test_a_row_whose_words_and_control_do_not_fit_puts_the_control_below_and_cuts_long_words() {
        controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
        showLevel("network");
        const toggle = control("wiredState");
        const row = rowOf(toggle);
        row.label = "a long word for the wired connection that cannot share its line with its state";
        waitForRendering(side);
        const words = findChild(row, "words");
        compare(findChild(row, "holder").x, 0);
        compare(findChild(row, "holder").y, words.height + Tokens.spaceXs, "space-xs below the words");
        compare(row.height, words.height + Tokens.spaceXs + toggle.implicitHeight);
        compare(words.width, row.width);
        verify(words.truncated, "the words are cut, not wrapped");
        compare(words.lineCount, 1);
    }



    // As they stand: dunkel, the grid at the foot as one stop, then the close button.
    function test_tab_and_the_arrows_reach_every_control_in_order() {
        giveBluetooth(controls);
        side.show(0);
        const names = ["dark", "bluetoothTile", "close"];
        const order = names.map(name => findChild(side, name));
        verify(order[0].activeFocus);
        for (let k = 1; k < order.length; k++) {
            keyClick(Qt.Key_Tab);
            verify(order[k].activeFocus, `Tab to ${names[k]}`);
        }
        for (let k = order.length - 2; k >= 0; k--) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
            verify(order[k].activeFocus, `Shift+Tab to ${names[k]}`);
        }
        keyClick(Qt.Key_Up);
        verify(findChild(side, "pivot").activeFocus, "↑ from the first to the pivot");
        keyClick(Qt.Key_Down);
        verify(order[0].activeFocus, "↓ from the pivot to the first");
        keyClick(Qt.Key_Down);
        verify(order[1].activeFocus, "↓ from dunkel into the grid");
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Down);
        verify(findChild(side, "close").activeFocus, "the arrows never leave the panel");
    }

    // Every item of a type inside an item, its own included.
    function allOf(item: var, type: var): var {
        return (item instanceof type ? [item] : []).concat(...Array.from(item.children).map(child => allOf(child, type)));
    }

    // Above the grid (states.md:356–366): the output's volume, each display's brightness and dunkel, nothing
    // more; at the foot the tiles in their fixed order (states.md:347–355).
    function test_above_the_grid_stand_only_volume_brightness_and_dunkel_and_the_tiles_go_ton_netz_bluetooth_nicht_stoeren_akku_sitzung() {
        giveSound(controls);
        giveDisplays(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        showSettled(0);
        const parts = [rowOf(control("outputVolume")), rowOf(control("display0Brightness")), rowOf(control("display1Brightness")), control("dark")];
        const tops = parts.map(part => part.mapToItem(controls, 0, 0).y);
        for (let k = 1; k < parts.length; k++)
            verify(tops[k] > tops[k - 1], `part ${k} below part ${k - 1}`);
        const above = control("above");
        verify(parts.every(part => side.within(above, part)), "all in the block above the grid");
        compare(allOf(above, Toggle).filter(toggle => toggle.visible).map(toggle => toggle.label), ["dunkel"], "the one switch");
        compare(allOf(above, ToggleButton).length, 0, "no toggle button");
        compare(allOf(above, Segments).length, 0, "no segments");
        const grid = control("areas");
        const dark = control("dark");
        verify(grid.mapToItem(controls, 0, 0).y >= dark.mapToItem(controls, 0, dark.height).y + Tokens.spaceM, "the grid last");
        const names = ["soundTile", "networkTile", "bluetoothTile", "quietTile", "batteryTile", "sessionTile"];
        compare(grid.shownTiles().map(tile => tile.objectName), names, "ton, netz, bluetooth, nicht stören, akku, sitzung");
    }

    function test_nicht_stoeren_and_sitzung_always_have_a_tile_and_an_area_without_its_devices_has_none() {
        side.show(0);
        verify(!control("soundTile").visible, "ton without audio devices");
        verify(!control("networkTile").visible, "netz without a network device");
        verify(!control("bluetoothTile").visible, "bluetooth without an adapter");
        verify(!control("batteryTile").visible, "akku without a battery");
        compare(control("areas").shownTiles(), [control("quietTile"), control("sessionTile")]);
    }

    // A state that is only on or off has no tile (states.md:356–366): a row with a switch, like the sliders above it.
    function test_dunkel_is_a_row_with_a_switch_as_wide_and_as_tall_as_the_sliders_rows_its_word_at_the_trailing_end() {
        giveSound(controls);
        for (const density of ["comfortable", "compact"]) {
            Prefs.density = density;
            showSettled(0);
            const dark = control("dark");
            const ground = findChild(side, "ground");
            const sliders = rowOf(control("outputVolume"));
            compare(dark.height, Tokens.controlHeight, density);
            compare(dark.height, sliders.height, "the size of a slider's row");
            compare([dark.mapToItem(ground, 0, 0).x, dark.width], [sliders.mapToItem(ground, 0, 0).x, sliders.width], "from edge to edge like it");
            const label = findChild(dark, "label");
            const word = findChild(dark, "word");
            compare(label.text, "dunkel");
            compare(label.mapToItem(dark, 0, 0).x, 0, "its name leads");
            compare(word.mapToItem(dark, word.width, 0).x, dark.width, "the switch's word ends it");
            verify(!findChild(control("above"), "heading"), "no heading over it");
            verify(side.within(findChild(side, "scroller"), dark), "in the scroll");
        }
    }

    function test_dunkel_and_each_switch_that_heads_a_level_are_rows() {
        giveNetworks(controls);
        giveBluetooth(controls);
        showSettled(0);
        for (const name of ["dark", "wifiSwitch", "bluetoothSwitch", "doNotDisturb"])
            verify(control(name).asRow, name);
    }

    // Its rows are a form's controls, not a list (forms.md); they stand space-m apart in a level.
    function test_the_rows_of_a_level_stand_space_m_apart_on_no_hairline() {
        showLevel("session");
        const lock = rowOf(control("lock"));
        const actions = rowOf(control("sessionActions"));
        compare(hairlinesIn(lock).length + hairlinesIn(actions).length, 0);
        compare(actions.y - (lock.y + lock.height), Tokens.spaceM, "a level's parts are space-m apart");
        compare(findChild(lock, "holder").x, 0, "a row without words has its control at the start");
    }

    function test_with_nicht_stoeren_only_critical_notifications_toast_and_the_others_go_quietly_into_the_list() {
        showLevel("quiet");
        mouseClick(control("doNotDisturb"));
        verify(controls.doNotDisturb);
        notify({ summary: "anna" });
        compare(toaster.open, null, "no toast");
        compare(board.rows.length, 1, "but in the list");
        verify(board.rows[0].unseen);
        notify({ summary: "battery low", urgency: NoticeBoard.Critical });
        verify(toaster.open !== null, "a critical one toasts");
        compare(toaster.open.title, "battery low");
        mouseClick(control("doNotDisturb"));
        verify(!board.quiet, "off again");
    }

    // 13:00 UTC is 14:00 on a wall clock an hour east of UTC.
    function setQuietClock() {
        controls.quiet.clock = () => Date.UTC(2026, 10, 8, 13, 0);
        controls.quiet.zoneOffset = () => 60;
    }

    function test_the_tile_nicht_stoeren_says_aus_its_end_or_an_and_reads_name_and_word() {
        setQuietClock();
        showSettled(0);
        const tile = control("quietTile");
        compare(tile.glyph, "bell");
        compare(tile.name, "nicht stören");
        compare(stateOf("quietTile"), "aus");
        controls.setDoNotDisturb(true);
        compare(stateOf("quietTile"), "an", "on without an end");
        controls.quiet.choose("hour");
        compare(stateOf("quietTile"), "bis 15:00", "its end");
        compare(tile.Accessible.name, "nicht stören, bis 15:00");
        controls.quiet.choose("morning");
        compare(stateOf("quietTile"), "bis 07:00");
        controls.setDoNotDisturb(false);
        compare(stateOf("quietTile"), "aus");
    }

    function test_the_level_nicht_stoeren_has_its_switch_first_then_dauer_whose_lengths_switch_it_on_with_their_end() {
        setQuietClock();
        const level = showLevel("quiet");
        const quiet = control("doNotDisturb");
        const lengths = control("quietLength");
        verify(quiet instanceof Toggle);
        verify(quiet.activeFocus, "the focus on the switch");
        compare(quiet.label, "nicht stören");
        verify(rowOf(lengths).mapToItem(level, 0, 0).y > quiet.mapToItem(level, 0, 0).y, "dauer below the switch");
        compare(rowOf(lengths).label, "dauer");
        compare(lengths.options, ["bis aus", "1 stunde", "bis morgen"]);
        compare(lengths.currentIndex, -1, "none chosen while off");
        mouseClick(quietOptions()[1]);
        verify(controls.doNotDisturb, "on at once");
        compare(controls.quiet.choice, "hour");
        compare(lengths.currentIndex, 1);
        verify(quiet.checked, "the switch follows");
        compare(stateOf("quietTile"), "bis 15:00");
        mouseClick(quiet);
        verify(!controls.doNotDisturb, "the switch turns it off");
        compare(lengths.currentIndex, -1);
        compare(stateOf("quietTile"), "aus");
    }

    // The bar's middle, the Start's command and a restart of the shell all change it from elsewhere.
    function test_an_end_set_from_elsewhere_shows_in_the_switch_the_lengths_and_the_tile() {
        setQuietClock();
        showLevel("quiet");
        const quiet = control("doNotDisturb");
        const lengths = control("quietLength");
        controls.quiet.choose("morning");
        verify(quiet.checked);
        compare(lengths.currentIndex, 2);
        compare(stateOf("quietTile"), "bis 07:00");
        const saved = controls.quiet.saved;
        controls.quiet.stop();
        verify(!quiet.checked);
        compare(lengths.currentIndex, -1);
        controls.quiet.restore(saved);
        verify(quiet.checked, "back after a restart");
        compare(lengths.currentIndex, 2);
        compare(stateOf("quietTile"), "bis 07:00");
        controls.setDoNotDisturb(true);
        compare(lengths.currentIndex, 0, "the Start's command: until switched off");
        compare(stateOf("quietTile"), "an");
    }

    function test_the_keys_choose_a_length_of_nicht_stoeren_at_once_and_its_ring_shows_whole() {
        showLevel("quiet");
        keyClick(Qt.Key_Tab);
        const lengths = control("quietLength");
        verify(lengths.activeFocus);
        keyClick(Qt.Key_Right);
        compare(controls.quiet.choice, "open", "the first length");
        keyClick(Qt.Key_End);
        compare(controls.quiet.choice, "morning");
        verify(controls.quiet.endWord.startsWith("bis "));
        waitForFrame(side);
        compare(ringsShowing(lengths), 1);
        compare(RingCut.side(RingCut.cut(lengths)), "");
    }

    function test_the_switch_of_nicht_stoeren_reads_its_name_and_its_state() {
        showLevel("quiet");
        const quiet = control("doNotDisturb");
        compare(quiet.Accessible.role, Accessible.Switch);
        compare(quiet.Accessible.name, "nicht stören");
        verify(!quiet.Accessible.checked);
        controls.setDoNotDisturb(true);
        verify(quiet.Accessible.checked);
    }

    function test_the_tile_sitzung_says_the_login_name_and_its_level_holds_energieprofil_sperren_and_sitzung() {
        controls.userName = "robin";
        showSettled(0);
        const tile = control("sessionTile");
        compare(tile.glyph, "user");
        compare(tile.name, "sitzung");
        compare(stateOf("sessionTile"), "robin");
        compare(tile.Accessible.name, "sitzung, robin");
        const level = showLevel("session");
        compare(findChild(level, "back").text, "zurück · sitzung");
        const rows = [rowOf(control("powerProfile")), rowOf(control("lock")), rowOf(control("sessionActions"))];
        verify(rows.every(row => row.visible && side.within(level, row)), "all three in the level");
        verify(rows[0].y < rows[1].y && rows[1].y < rows[2].y, "energieprofil, sperren, sitzung …");
        verify(control("powerProfile").activeFocus, "the focus on its first control");
    }

    // Orca reads each tile as "name, word" (states.md:334–339).
    function test_each_tile_reads_its_name_and_its_word() {
        giveSound(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        controls.userName = "robin";
        showSettled(0);
        const names = control("areas").shownTiles().map(tile => tile.Accessible.name);
        compare(names, ["ton, Speakers", "netz, Home", "bluetooth, Headphones", "nicht stören, aus", "sitzung, robin"]);
    }

    // A screen 1080 px high less the app bar, one screen that can be dimmed, no player, with or without a battery: the
    // section above the grid, the free space and the rows of tiles fit without a scroll.
    function test_on_a_1080_px_screen_the_panel_fits_without_a_scroll_data() {
        const tags = [];
        for (const density of ["comfortable", "compact"]) {
            for (const tiles of [5, 6])
                tags.push({ tag: `${tiles} tiles, ${density}`, density, tiles });
        }
        return tags;
    }

    function test_on_a_1080_px_screen_the_panel_fits_without_a_scroll(data) {
        Prefs.density = data.density;
        scene.height = 1024;
        giveSound(controls);
        const model = createTemporaryObject(displayModelComponent, testCase);
        model.append({ name: "display0", title: "Built-in Screen", brightness: 51, max: 255 });
        controls.displays = model;
        giveNetworks(controls);
        giveBluetooth(controls);
        controls.userName = "robin";
        if (data.tiles === 6)
            giveBattery(controls);
        showSettled(0);
        const scroller = named("scroller");
        const needed = Tokens.spaceM + control("above").height + Tokens.spaceM + control("areas").height + Tokens.spaceL;
        console.info(`steuerung at 1024 px, ${data.tiles} tiles, ${data.density}: needs ${needed} px of ${scroller.height}`);
        compare(control("areas").shownTiles().length, data.tiles);
        compare(scroller.height, 948, "premise: the room below the head");
        verify(needed <= scroller.height, `needs ${needed} px of ${scroller.height}`);
        verify(!scroller.interactive, `no scroll: ${scroller.contentHeight} in ${scroller.height}`);
    }

    function test_on_a_1080_px_screen_a_player_and_two_screens_fit_too() {
        Prefs.density = "comfortable";
        scene.height = 1024;
        giveSound(controls);
        giveDisplays(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        controls.choice.players = [createTemporaryObject(playerComponent, testCase)];
        showSettled(0);
        const scroller = named("scroller");
        verify(control("nowPlaying").visible, "läuft gerade stands first");
        verify(!scroller.interactive, `no scroll: ${controls.contentHeight + Tokens.spaceL} in ${scroller.height}`);
    }

    function test_nicht_stoeren_switches_with_a_press_on_its_switch_and_follows_a_switch_from_elsewhere() {
        showLevel("quiet");
        const quiet = control("doNotDisturb");
        mouseClick(quiet);
        verify(controls.doNotDisturb);
        verify(quiet.checked);
        compare(controls.quiet.choice, "open", "on until it is switched off");
        compare(controls.quiet.middleParts, [], "no time left to show");
        controls.setDoNotDisturb(false);
        verify(!quiet.checked, "as the Start's command does");
        verify(!controls.doNotDisturb);
        controls.setDoNotDisturb(true);
        verify(quiet.checked);
        compare(control("quietLength").currentIndex, 0, "bis aus");
    }

    function quietOptions(): var {
        return Array.from(findChild(control("quietLength"), "options").children).filter(item => item instanceof Rectangle);
    }

    // The grid of opener tiles at the foot of steuerung and the levels its tiles open (states.md:321–400).

    function arrow(code: int): var {
        return { key: code, text: "", modifiers: Qt.NoModifier };
    }

    function stateOf(name: string): string {
        return findChild(control(name), "state").text;
    }

    // What stands in steuerung from the top down, the grid last.
    function blockParts(): var {
        const above = control("above");
        return [...Array.from(above.children).filter(part => part.visible && part.height > 0), control("areas")];
    }

    function test_all_of_steuerung_is_one_block_at_the_foot_space_m_between_its_parts_and_the_free_space_above_it_data() {
        return [{ tag: "1080 px", height: 1024 }, { tag: "portrait", height: 1864 }];
    }

    function test_all_of_steuerung_is_one_block_at_the_foot_space_m_between_its_parts_and_the_free_space_above_it(data) {
        giveSound(controls);
        giveDisplays(controls);
        testCase.height = data.height;
        scene.height = data.height;
        const player = createTemporaryObject(playerComponent, testCase);
        for (const players of [[], [player]]) {
            controls.choice.players = players;
            showSettled(0);
            const ground = findChild(side, "ground");
            const parts = blockParts();
            compare(parts.length, players.length + 5, "premise: the player, volume, two screens, dunkel and the grid");
            verify(!named("scroller").interactive, "premise: it all fits");
            compare(parts[parts.length - 1].mapToItem(ground, 0, control("areas").height).y, ground.height - Tokens.spaceL, "on the sheet's padding at its foot");
            for (let k = 1; k < parts.length; k++)
                compare(parts[k].mapToItem(ground, 0, 0).y - parts[k - 1].mapToItem(ground, 0, parts[k - 1].height).y, Tokens.spaceM, `space-m above part ${k}`);
            const pivot = findChild(side, "pivot");
            compare(pivot.y, Tokens.spaceL, "the title stays at the top");
            verify(parts[0].mapToItem(ground, 0, 0).y - (pivot.y + pivot.height) > 100, "the free space lies between the title and the block");
        }
    }

    function test_a_player_that_comes_lets_the_block_grow_upward_and_moves_nothing_below_it() {
        giveSound(controls);
        scene.height = 1000;
        testCase.height = 1000;
        showSettled(0);
        const tops = () => ["outputVolume", "dark", "areas"].map(name => control(name).mapToItem(scene, 0, 0).y);
        const before = tops();
        controls.choice.players = [createTemporaryObject(playerComponent, testCase)];
        waitForFrame(side);
        verify(control("nowPlaying").visible);
        compare(tops(), before);
        compare(control("nowPlaying").mapToItem(scene, 0, control("nowPlaying").height).y + Tokens.spaceM, control("outputMute").parent.mapToItem(scene, 0, 0).y, "it stands on top of the block");
    }

    // Whether an edge of the level runs across a part above the grid; undefined where it runs along one of the part's own,
    // as it then cuts nothing off.
    function isCutBy(level: var, part: var): var {
        const top = part.mapToItem(scene, 0, 0).y;
        const edges = [level.mapToItem(scene, 0, 0).y, level.mapToItem(scene, 0, level.height).y];
        if (edges.some(edge => [top, top + part.height].some(own => Math.abs(edge - own) <= 1)))
            return undefined;
        return edges.some(edge => edge > top && edge < top + part.height);
    }

    // An open level ends at the foot and, taller than the grid, reaches into what stands above it.
    function test_an_open_level_leaves_nothing_above_the_grid_showing_cut_off() {
        giveSound(controls);
        controls.choice.players = [createTemporaryObject(playerComponent, testCase)];
        giveDisplays(controls);
        const level = showLevel("sound");
        const parts = blockParts().slice(0, -1);
        const cut = [];
        // The panel's height moves the level's top edge over every part.
        for (let height = 400; height <= 700; height += 12) {
            scene.height = height;
            waitForFrame(side);
            for (const part of parts) {
                const inPart = isCutBy(level, part);
                if (inPart === undefined)
                    continue;
                compare(part.opacity, inPart ? 0 : 1, `at ${height}: the part from ${part.mapToItem(scene, 0, 0).y}`);
                if (inPart)
                    cut.push(part);
            }
        }
        verify(cut.length > 0, "premise: some height cuts a part");
        side.reveal(null);
        verify(parts.every(part => part.opacity === 1), "back at the grid all of it shows");
    }

    function test_a_part_that_a_screen_moves_under_the_edge_of_an_open_level_hides_and_shows_again_once_it_moves_back() {
        giveSound(controls);
        const displays = giveDisplays(controls);
        const level = showLevel("sound");
        const dark = control("dark");
        const screen = { name: "display1", title: "Monitor", brightness: 30, max: 100 };
        let cutHeights = 0;
        for (let height = 520; height <= 600; height += 8) {
            scene.height = height;
            waitForFrame(side);
            if (isCutBy(level, dark) !== false)
                continue;
            displays.remove(1);
            waitForFrame(side);
            const cut = isCutBy(level, dark) === true;
            if (cut)
                compare(dark.opacity, 0, `at ${height}: moved under the edge`);
            displays.append(screen);
            waitForFrame(side);
            if (cut)
                compare(dark.opacity, 1, `at ${height}: moved back`);
            cutHeights += cut ? 1 : 0;
        }
        verify(cutHeights > 0, "premise: at some height the edge comes to cut it");
    }

    function test_a_panel_taller_than_its_room_scrolls_as_one_with_the_grid_last_space_m_after_what_stands_above() {
        giveSound(controls);
        giveDisplays(controls);
        giveBluetooth(controls);
        scene.height = 400;
        showSettled(0);
        const scroller = named("scroller");
        const grid = control("areas");
        verify(scroller.interactive, "one scroll for all");
        compare(control("above").y, Tokens.spaceM, "space-m below the head");
        compare(grid.y, control("above").y + control("above").height + Tokens.spaceM, "space-m after what stands above it");
        verify(side.within(scroller, grid) && side.within(scroller, control("dark")), "the switch of dunkel and the grid scroll along");
        compare(grid.mapToItem(scroller.contentItem, 0, grid.height).y + Tokens.spaceL, scroller.contentHeight, "the grid last, then the sheet's padding");
    }

    function test_the_grid_has_two_columns_of_half_the_content_width_space_s_apart_and_rows_as_high_as_its_tiles_show() {
        giveSound(controls);
        showSettled(0);
        const grid = control("areas");
        const ton = control("soundTile");
        const quiet = control("quietTile");
        const session = control("sessionTile");
        const half = (side.contentWidth - Tokens.spaceS) / 2;
        compare(grid.width, side.contentWidth);
        compare(grid.mapToItem(findChild(side, "ground"), 0, 0).x, Tokens.spaceM, "at the content's edge");
        for (const tile of [ton, quiet, session])
            compare(tile.width, half, `${tile.name}: half the content`);
        compare(ton.x, 0);
        compare(quiet.x, half + Tokens.spaceS, "space-s apart");
        compare(quiet.y, ton.y, "on one row");
        compare(session.x, 0);
        compare(session.y, ton.y + grid.rowSize + Tokens.spaceS, "the next row space-s below");
    }

    // The height a tile has from what it shows: its padding, icon, name and state word (states.md:340–346).
    function heightFromParts(tile: var): real {
        return 2 * Geometry.tilePadding + Tokens.tileIcon + findChild(tile, "name").height + findChild(tile, "state").height;
    }

    function test_every_opener_tile_is_as_high_as_its_parts_and_the_icon_name_and_word_never_overlap_data() {
        const tags = [];
        for (const colours of ["light", "dark", "black", "black-contrast"]) {
            for (const density of ["comfortable", "compact"])
                tags.push({ tag: `${colours}, ${density}`, colours, density });
        }
        return tags;
    }

    function test_every_opener_tile_is_as_high_as_its_parts_and_the_icon_name_and_word_never_overlap(data) {
        useColours(data.colours);
        Prefs.density = data.density;
        const sound = giveSound(controls);
        sound.speakers.description = "Navi 21/23 HDMI/DP Audio Controller Digital Stereo (HDMI 3) of the monitor on the left";
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        controls.userName = "robin";
        showSettled(0);
        const grid = control("areas");
        const tiles = grid.shownTiles();
        compare(tiles.length, 6);
        verify(findChild(control("soundTile"), "state").truncated, "premise: a long word is cut with an ellipsis");
        const half = (side.contentWidth - Tokens.spaceS) / 2;
        for (const tile of tiles) {
            const icon = findChild(tile, "glyph");
            const name = findChild(tile, "name");
            const state = findChild(tile, "state");
            compare(tile.width, half, `${tile.name}: half the content wide`);
            verify(name.height > 0 && state.height > 0, `${tile.name}: both words have a line`);
            compare(tile.height, heightFromParts(tile), `${tile.name}: as high as its parts`);
            compare(tile.height, grid.rowSize, `${tile.name}: one height for the grid`);
            const nameTop = name.mapToItem(tile, 0, 0).y;
            const stateTop = state.mapToItem(tile, 0, 0).y;
            verify(icon.mapToItem(tile, 0, icon.height).y <= nameTop + 0.01, `${tile.name}: the icon ends before the name`);
            verify(nameTop + name.height <= stateTop + 0.01, `${tile.name}: the name ends before the word`);
            verify(stateTop + state.height + Geometry.tilePadding <= tile.height + 0.01, `${tile.name}: the word stands in the padding`);
            verify(!name.truncated, `${tile.name}: its name fits`);
        }
    }

    function test_the_rows_of_the_grid_are_space_s_apart_and_every_row_has_the_one_height() {
        giveSound(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        showSettled(0);
        const grid = control("areas");
        const tiles = grid.shownTiles();
        compare(tiles.length, 6);
        for (let k = 2; k < tiles.length; k += 2)
            compare(tiles[k].y - tiles[k - 2].y, grid.rowSize + Tokens.spaceS, `row ${k / 2}: space-s below the one before`);
        compare(grid.height, 3 * grid.rowSize + 2 * Tokens.spaceS);
        const tallest = tiles.reduce((most, tile) => Math.max(most, tile.implicitHeight), 0);
        compare(grid.rowSize, tallest, "the highest of what its tiles show");
    }

    function test_the_grid_is_one_tab_stop_its_arrows_go_to_the_next_tile_and_stay_at_its_edge_and_home_and_end_go_to_its_ends() {
        giveSound(controls);
        showSettled(0);
        const grid = control("areas");
        const ton = control("soundTile");
        const quiet = control("quietTile");
        const session = control("sessionTile");
        control("dark").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(ton.activeFocus, "Tab reaches the first tile");
        verify(grid.handleKey(arrow(Qt.Key_Right)), "→ is the grid's");
        verify(quiet.activeFocus, "the next tile that way");
        verify(grid.handleKey(arrow(Qt.Key_Right)), "at the edge the grid still takes it");
        verify(quiet.activeFocus, "and the focus stays");
        verify(grid.handleKey(arrow(Qt.Key_Home)));
        verify(grid.handleKey(arrow(Qt.Key_Down)));
        verify(session.activeFocus, "↓ to the tile below");
        verify(grid.handleKey(arrow(Qt.Key_Down)));
        verify(session.activeFocus, "no row below: ↓ stays");
        verify(grid.handleKey(arrow(Qt.Key_Home)));
        verify(ton.activeFocus, "Home: the first tile");
        verify(grid.handleKey(arrow(Qt.Key_End)));
        verify(session.activeFocus, "End: the last");
        keyClick(Qt.Key_Tab);
        verify(findChild(side, "close").activeFocus, "the next Tab leaves the grid");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(session.activeFocus, "Shift+Tab comes back to the tile last focused");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(control("dark").activeFocus, "and the next leaves it the other way");
        ton.forceActiveFocus();
        keyClick(Qt.Key_Up);
        verify(ton.activeFocus, "a real ↑ on the first row stays in the grid");
        keyClick(Qt.Key_Left);
        verify(ton.activeFocus);
        verify(side.open);
    }

    function test_the_ton_tile_names_the_output_says_stumm_while_it_is_muted_and_without_an_output_the_input() {
        const sound = giveSound(controls);
        showSettled(0);
        const ton = control("soundTile");
        compare(ton.name, "ton");
        compare(ton.glyph, "speaker");
        compare(stateOf("soundTile"), "Speakers");
        compare(ton.Accessible.name, "ton, Speakers");
        sound.speakers.audio.muted = true;
        compare(stateOf("soundTile"), "stumm", "the output muted");
        compare(ton.Accessible.name, "ton, stumm");
        sound.speakers.audio.muted = false;
        controls.output = sound.headphones;
        compare(stateOf("soundTile"), "Headphones", "another output");
        controls.output = null;
        compare(stateOf("soundTile"), "Microphone", "without an output, the input");
    }

    function test_a_press_on_a_tile_opens_its_level_over_the_panel_below_its_head_on_the_ground_data() {
        const ways = ["click", "Enter", "Space", "finger"];
        const areas = [["soundTile", "sound", "ton"], ["sessionTile", "session", "sitzung"]];
        return areas.reduce((all, [tile, level, name]) => all.concat(ways.map(way => ({ tag: `${name} by ${way}`, tile, level, name, way }))), []);
    }

    function pressTile(tile: var, way: string) {
        const scroller = named("scroller");
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height);
        waitForFrame(side);
        if (way === "click") {
            mouseClick(tile);
        } else if (way === "finger") {
            const at = tile.mapToItem(scene, tile.width / 2, tile.height / 2);
            const touch = touchEvent(scene);
            touch.press(0, scene, at.x, at.y).commit();
            touch.release(0, scene, at.x, at.y).commit();
        } else {
            tile.forceActiveFocus(Qt.TabFocusReason);
            keyClick(way === "Enter" ? Qt.Key_Return : Qt.Key_Space);
        }
    }

    function test_a_press_on_a_tile_opens_its_level_over_the_panel_below_its_head_on_the_ground(data) {
        giveSound(controls);
        giveDisplays(controls);
        showSettled(0);
        const level = findChild(controls, data.level);
        verify(!level.open);
        pressTile(control(data.tile), data.way);
        verify(level.open, "it opens");
        verify(level.visible);
        waitForFrame(side);
        const ground = findChild(side, "ground");
        const levels = findChild(side, "levels");
        const pivot = findChild(side, "pivot");
        compare(levels.mapToItem(ground, 0, 0).y, pivot.y + pivot.height, "from below the pivot");
        compare(levels.mapToItem(ground, 0, levels.height).y, ground.height, "to the floor");
        compare(levels.x, 0);
        compare(levels.width, ground.width, "across the ground");
        verify(!(levels instanceof Rectangle), "the room paints nothing of its own");
        const levelGround = findChild(level, "ground");
        compare(levelGround.color, Tokens.color.bg, "the level on the panel's ground, its own");
        compare(levelGround.mapToItem(level, 0, 0, levelGround.width, levelGround.height), Qt.rect(0, 0, level.width, level.height), "all over it");
        compare(level.mapToItem(ground, 0, 0).x, Tokens.spaceM, "as wide as the content, at its edge");
        compare(level.width, side.contentWidth);
        verify(level.y >= 0 && level.y + level.height <= levels.height, "inside the room below the head");
        const back = findChild(level, "back");
        compare(back.text, `zurück · ${data.name}`);
        verify(back.isBack);
        compare(back.mapToItem(level, 0, 0).x, Geometry.focusRingReach, "a focus ring's reach inside its edge");
        compare(back.mapToItem(level, 0, 0).y, Geometry.focusRingReach, "and below its top");
        verify(!findChild(level, "heading"), "the rows without their group's heading");
        const rows = shownRows(level);
        verify(rows.length > 0);
        compare(rows[0].mapToItem(level, 0, 0).y, back.mapToItem(level, 0, 0).y + back.height + Tokens.spaceM, "the rows space-m after the back row");
        verify(findChild(side, "pivot").visible && findChild(side, "close").visible, "pivot and close button stay");
        const children = Array.from(ground.children);
        verify(children.indexOf(findChild(side, "close")) > children.indexOf(levels), "the close button over the level");
    }

    // The tile of each area and the level it opens, in the grid's order.
    readonly property var areaPairs: [["soundTile", "sound"], ["networkTile", "network"], ["bluetoothTile", "bluetooth"], ["quietTile", "quiet"], ["batteryTile", "battery"], ["sessionTile", "session"]]

    // A panel 1024 px high, comfortable, with every area's tile, the akku one only with a battery; one screen that can
    // be dimmed. Not yet shown.
    function giveAreas(withBattery: bool) {
        Prefs.density = "comfortable";
        scene.height = 1024;
        giveSound(controls);
        const model = createTemporaryObject(displayModelComponent, testCase);
        model.append({ name: "display0", title: "Built-in Screen", brightness: 51, max: 255 });
        controls.displays = model;
        giveNetworks(controls);
        giveBluetooth(controls);
        controls.userName = "robin";
        if (withBattery)
            giveBattery(controls);
    }

    // The areas whose tile shows, as [tile name, level name].
    function shownAreas(): var {
        return areaPairs.filter(([tile]) => control(tile).visible);
    }

    // Where the room of the levels begins and ends, in the levels' room: the facet's content, as much of it as shows.
    function roomTop(): real {
        return Math.max(0, controls.mapToItem(findChild(side, "levels"), 0, 0).y);
    }

    function roomBottom(): real {
        const levels = findChild(side, "levels");
        return Math.min(levels.height, controls.mapToItem(levels, 0, controls.height).y);
    }

    // Where a tile's top edge is laid out, in the levels' room, whatever its press shows.
    function tileTop(tile: var): real {
        return tile.parent.mapToItem(findChild(side, "levels"), tile.x, tile.y).y;
    }

    // The panel on steuerung with the tile focused, as Tab brings it, and its level opened by Enter.
    function openFromTile(tileName: string, levelName: string): var {
        showSettled(0);
        control(tileName).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        const level = findChild(controls, levelName);
        verify(level.open, levelName);
        waitForFrame(side);
        return level;
    }

    function closeLevel(level: var) {
        level.leave();
        verify(!level.open);
    }

    function test_every_level_is_as_tall_as_the_tallest_of_the_tiles_that_show_data() {
        return [{ tag: "five tiles", battery: false }, { tag: "six tiles", battery: true }];
    }

    function test_every_level_is_as_tall_as_the_tallest_of_the_tiles_that_show(data) {
        giveAreas(data.battery);
        showSettled(0);
        const areas = shownAreas();
        compare(areas.length, data.battery ? 6 : 5);
        const natural = {};
        const heights = {};
        for (const [, name] of areas) {
            const level = findChild(controls, name);
            side.reveal(level);
            natural[name] = level.naturalHeight;
            heights[name] = level.height;
            side.reveal(null);
        }
        const tallest = Math.max(...Object.values(natural));
        console.info(`levels at 1024 px, ${areas.length} tiles: ${JSON.stringify(natural)}`);
        verify(tallest > Math.min(...Object.values(natural)), "premise: the levels differ in what they hold");
        for (const [, name] of areas)
            fuzzyCompare(heights[name], tallest, 0.01, `${name}: the tallest one's height`);
    }

    // The same panel with `count` networks in all.
    function giveManyNetworks(count: int) {
        const networks = giveNetworks(controls);
        const known = networks.device.networks.values.length;
        const more = Array.from({ length: count - known }, (_, k) => createTemporaryObject(networkComponent, testCase, { name: `Extra ${k}`, signalStrength: 0.1 + k / 1000, security: 3 }));
        networks.device.networks.values = [...networks.device.networks.values, ...more];
    }

    function test_opening_another_level_builds_at_most_the_rows_netz_stands_with_and_leaves_the_common_height_as_it_is() {
        giveAreas(true);
        giveManyNetworks(30);
        showSettled(0);
        const inline = findChild(controls, "networkItems");
        const all = findChild(controls, "allNetworkItems");
        let built = 0;
        inline.itemAdded.connect(() => built++);
        all.itemAdded.connect(() => built++);
        const heights = {};
        for (const name of ["sound", "bluetooth"]) {
            built = 0;
            const level = findChild(controls, name);
            side.reveal(level);
            verify(built <= controls.inlineNetworkLimit, `${name}: ${built} network rows built`);
            compare(all.count, 0, `${name}: the list of all stays empty`);
            heights[name] = level.height;
            side.reveal(null);
        }
        const network = findChild(controls, "network");
        side.reveal(network);
        compare(inline.count, controls.inlineNetworkLimit, "netz open lists its five");
        fuzzyCompare(heights.sound, network.height, 0.01, "the height the others had is the one netz has with its rows built");
        fuzzyCompare(heights.bluetooth, network.height, 0.01);
    }

    // "läuft gerade" on top of the block, where no level reaches; gives back its player.
    function givePlayerAboveTheLevels(): var {
        const player = createTemporaryObject(playerComponent, testCase);
        controls.choice.players = [player];
        return player;
    }

    function test_a_press_outside_while_a_list_chosen_in_place_stands_leaves_the_level_as_it_is() {
        giveAreas(true);
        const player = givePlayerAboveTheLevels();
        testCase.height = scene.height;
        const level = openFromTile("networkTile", "network");
        mouseClick(control("allNetworks"));
        verify(control("networks").open, "premise: the list of all stands");
        const before = whatWasAsked();
        const button = control("playPause");
        mouseClick(button, button.width / 2, button.height / 2);
        verify(level.open && control("networks").open, "the level and its list stand, as Rekta's guard does nothing then");
        compare([whatWasAsked(), player.toggled], [before, 0], "and nothing acted");
        control("networks").leave();
        mouseClick(button, button.width / 2, button.height / 2);
        verify(!level.open, "the list gone, a press outside shrinks the level back");
    }

    function test_a_level_opened_from_outside_counts_its_own_height_though_its_tile_does_not_show() {
        giveAreas(true);
        scene.height = 600;
        controls.output = null;
        controls.input = null;
        controls.ownProcessId = 1000;
        controls.streams = Array.from({ length: 9 }, (_, k) => stream(70 + k, { "application.name": `Player ${k + 1}` }, 0.5));
        showSettled(0);
        verify(!control("soundTile").visible, "premise: ton has no tile");
        const sound = findChild(controls, "sound");
        side.reveal(sound);
        verify(sound.open);
        verify(sound.naturalHeight > roomBottom() - roomTop(), "premise: it is longer than the room");
        fuzzyCompare(sound.height, roomBottom() - roomTop(), 0.01, "as tall as the room: its own height counts");
    }

    function test_a_level_whose_tile_does_not_show_does_not_count_for_the_height_of_the_others() {
        giveAreas(true);
        controls.output = null;
        controls.input = null;
        controls.ownProcessId = 1000;
        controls.streams = Array.from({ length: 9 }, (_, k) => stream(70 + k, { "application.name": `Player ${k + 1}` }, 0.5));
        showSettled(0);
        verify(!control("soundTile").visible, "premise: ton has no tile");
        const sound = findChild(controls, "sound");
        const level = findChild(controls, "session");
        side.reveal(level);
        sound.layOutNow();
        verify(sound.measure() > level.height + 20, `premise: the level of ton is the taller: ${sound.measure()} for ${level.height}`);
        const others = shownAreas().map(([, name]) => findChild(controls, name));
        compare(others.length, 5);
        verify(others.every(other => other === level || other.measure() <= level.height + 0.01), "the tallest of those that show");
    }

    function test_the_levels_are_never_taller_than_the_room_that_shows_and_longer_ones_scroll_in_themselves() {
        giveAreas(true);
        scene.height = 400;
        showSettled(0);
        const scroller = named("scroller");
        const levels = findChild(side, "levels");
        verify(scroller.interactive, "premise: the panel scrolls");
        for (const [, name] of shownAreas()) {
            const level = findChild(controls, name);
            side.reveal(level);
            verify(level.height <= levels.height + 0.01, `${name}: not taller than the room`);
            compare(level.y + level.height <= roomBottom() + 0.01, true, `${name}: not below the room's foot`);
            verify(level.naturalHeight > level.height ? level.interactive : true, `${name}: scrolls in itself when it is longer`);
            side.reveal(null);
        }
        const tall = findChild(controls, "network");
        side.reveal(tall);
        verify(tall.naturalHeight > tall.height && tall.interactive, "premise: a level that is longer than the room");
        compare(scroller.contentY, 0, "and the panel under it does not scroll with it");
    }


    function test_a_level_of_a_tile_that_shows_only_in_part_stands_inside_the_room_that_shows() {
        giveAreas(true);
        scene.height = 300;
        showSettled(0);
        const scroller = named("scroller");
        verify(scroller.interactive, "premise: the panel scrolls");
        const tile = control("bluetoothTile");
        const inContent = tile.mapToItem(scroller.contentItem, 0, 0).y;
        scroller.contentY = Math.min(inContent + 40, scroller.contentHeight - scroller.height);
        waitForFrame(side);
        const top = tileTop(tile);
        verify(top < roomTop() - 1 && top + tile.height > roomTop() + 20, `premise: the tile shows only in part: ${top} to ${top + tile.height} below ${roomTop()}`);
        mouseClick(tile, tile.width / 2, roomTop() - top + 10);
        const level = findChild(controls, "bluetooth");
        verify(level.open, "the press on the part that shows opens it");
        verify(level.naturalHeight > roomBottom() - roomTop() || findChild(controls, "network").naturalHeight > roomBottom() - roomTop(), "premise: a level longer than what shows");
        verify(level.y >= roomTop() - 0.01, `not above the room: ${level.y} in ${roomTop()}`);
        verify(level.height <= roomBottom() - roomTop() + 0.01, `not taller than what shows: ${level.height}`);
        verify(level.y + level.height <= roomBottom() + 0.01, "ending in the room");
    }

    function test_the_level_stands_at_the_top_edge_of_its_tile_and_moves_up_only_as_far_as_it_must_to_end_at_the_foot_data() {
        const tags = [];
        for (const [tile] of [["soundTile"], ["networkTile"], ["bluetoothTile"], ["quietTile"], ["batteryTile"], ["sessionTile"]]) {
            for (const height of [1024, 520])
                tags.push({ tag: `${tile} at ${height} px`, tile, height });
        }
        return tags;
    }

    function test_the_level_stands_at_the_top_edge_of_its_tile_and_moves_up_only_as_far_as_it_must_to_end_at_the_foot(data) {
        giveAreas(true);
        scene.height = data.height;
        const level = openFromTile(data.tile, areaPairs.find(([tile]) => tile === data.tile)[1]);
        const tile = control(data.tile);
        const top = tileTop(tile);
        const bottom = level.y + level.height;
        verify(level.y >= roomTop() - 0.01, "not above the room");
        verify(bottom <= roomBottom() + 0.01, "not below the room's foot");
        verify(level.y <= top + 0.01, "its top edge is not below the tile's");
        if (level.y < top - 0.01)
            fuzzyCompare(bottom, roomBottom(), 0.01, "moved up: it ends at the foot");
        else
            compare(level.y, top, "it starts at its tile's top edge");
        fuzzyCompare(level.y, Math.max(roomTop(), Math.min(top, roomBottom() - level.height)), 0.01, "no higher than it must");
        closeLevel(level);
    }

    // The ways from a tile's centre to the first control of its level (the vertical part) at 1024 px, comfortable: the
    // limits are what the level's place gives for the three tiles named here, plus the ring's reach and a few px for
    // the lower tiles.
    function test_the_pointer_travels_a_short_way_from_a_tile_to_the_first_control_of_its_level_data() {
        const limits = { soundTile: [5, 65], networkTile: [16, 44], sessionTile: [246, 246] };
        const tags = [];
        for (const battery of [false, true]) {
            for (const tile of Object.keys(limits))
                tags.push({ tag: `${tile}, ${battery ? "six" : "five"} tiles`, tile, battery, limit: limits[tile][battery ? 1 : 0] + Geometry.focusRingReach + 3 });
        }
        return tags;
    }

    function test_the_pointer_travels_a_short_way_from_a_tile_to_the_first_control_of_its_level(data) {
        giveAreas(data.battery);
        showSettled(0);
        const tile = control(data.tile);
        if (!tile.visible)
            skip("no such tile here");
        const level = openFromTile(data.tile, areaPairs.find(([name]) => name === data.tile)[1]);
        const levels = findChild(side, "levels");
        const first = Window.activeFocusItem ?? level.Window.activeFocusItem;
        verify(level.isMine(first), "premise: the focus stands on the first control");
        const way = Math.abs(first.mapToItem(levels, 0, first.height / 2).y - tile.parent.mapToItem(levels, tile.x, tile.y + tile.height / 2).y);
        console.info(`way from ${data.tile} to ${first.objectName} (${data.battery ? "six" : "five"} tiles): ${way} px, at most ${data.limit}`);
        verify(way <= data.limit, `${way} px, at most ${data.limit}`);
    }

    function test_the_level_leaves_a_focus_rings_reach_clear_of_its_edges_and_the_ring_of_the_first_and_last_control_is_whole() {
        giveSound(controls);
        controls.ownProcessId = 1000;
        controls.streams = Array.from({ length: 7 }, (_, k) => stream(70 + k, { "application.name": `Player ${k + 1}` }, 0.5));
        const level = showLevel("sound");
        const reach = Geometry.focusRingReach;
        verify(level.interactive, "premise: it scrolls");
        for (const control of [inSound("back"), inSound("outputDevice")]) {
            const at = control.mapToItem(level.contentItem, 0, 0);
            compare(at.x, reach, `${control.objectName}: a ring's reach inside its leading edge`);
            compare(control.width, level.width - 2 * reach, `${control.objectName}: and its trailing`);
        }
        compare(inSound("back").mapToItem(level.contentItem, 0, 0).y, reach, "the back row a ring's reach below the top");
        const first = inSound("outputDevice");
        first.forceActiveFocus(Qt.TabFocusReason);
        compare(level.contentY, 0, "the first control needs no scroll");
        compare(RingCut.side(RingCut.cut(first)), "", "its ring is whole on all four sides");
        const last = inSound("inputVolume");
        last.forceActiveFocus(Qt.TabFocusReason);
        waitForFrame(side);
        compare(level.contentY, level.contentHeight - level.height, "scrolled to the end");
        const foot = last.mapToItem(level.contentItem, 0, last.height).y;
        compare(level.contentHeight - foot, reach, "a ring's reach below the last control");
        compare(RingCut.side(RingCut.cut(last)), "", "its ring is whole on all four sides");
        verify(shownWhole(last, level), "brought into view with the reach clear");
    }

    // What the controls asked for, as one text: a press that acts on a control shows here.
    function whatWasAsked(): string {
        return JSON.stringify([commands, chosenDevices.length, wifiSwitches, bluetoothSwitches, chosenProfiles, brightnessSets, locksAsked, sessionAsked, controls.doNotDisturb]);
    }

    function test_a_press_where_the_level_does_not_cover_shrinks_it_back_and_does_nothing_else_data() {
        return [{ tag: "mouse", finger: false }, { tag: "finger", finger: true }];
    }

    function pressAt(item: var, x: real, y: real, finger: bool) {
        if (!finger) {
            mouseClick(item, x, y);
            return;
        }
        const at = item.mapToItem(scene, x, y);
        const touch = touchEvent(scene);
        touch.press(0, scene, at.x, at.y).commit();
        touch.release(0, scene, at.x, at.y).commit();
    }

    function test_a_press_where_the_level_does_not_cover_shrinks_it_back_and_does_nothing_else(data) {
        giveAreas(true);
        const player = givePlayerAboveTheLevels();
        const before = whatWasAsked();
        const level = openFromTile("soundTile", "sound");
        const ton = control("soundTile");
        const button = control("playPause");
        const buttonAt = button.mapToItem(scene, button.width / 2, button.height / 2);
        verify(buttonAt.y < level.mapToItem(scene, 0, 0).y, "premise: the player lies above the level");
        pressAt(button, button.width / 2, button.height / 2, data.finger);
        verify(!level.open, "the level has shrunk back");
        verify(ton.activeFocus, "with the focus on its tile");
        compare(whatWasAsked(), before, "and nothing acted");
        compare(player.toggled, 0, "the player plays on");
        const again = openFromTile("soundTile", "sound");
        const levels = findChild(side, "levels");
        pressAt(levels, Tokens.spaceM / 2, again.y + 40, data.finger);
        verify(!again.open, "a press beside it, in the panel's padding, does the same");
        compare(whatWasAsked(), before);
    }

    function test_a_press_on_the_levels_own_empty_ground_leaves_it_standing() {
        giveAreas(true);
        const level = openFromTile("quietTile", "quiet");
        verify(level.height > level.naturalHeight + 20, "premise: it holds empty ground below its rows");
        for (const finger of [false, true]) {
            pressAt(level, level.width / 2, level.height - 6, finger);
            verify(level.open, `the level stays, by ${finger ? "finger" : "mouse"}`);
            pressAt(level, level.width - 3, level.height - 3, finger);
            verify(level.open, "also in its corner");
        }
    }

    function test_a_press_on_the_pivot_or_the_close_button_acts_as_it_did_with_a_level_open() {
        giveAreas(true);
        const level = openFromTile("soundTile", "sound");
        mouseClick(findChild(side, "pivot"), 20, 10);
        verify(level.open, "a press on the pivot's own place leaves the level, as before");
        mouseClick(findChild(side, "close"));
        verify(!side.open, "the close button sends the panel away");
        verify(!level.open);
    }

    function test_the_second_press_of_a_double_click_on_a_tile_acts_on_nothing_in_the_level_data() {
        const tags = [];
        for (const tile of ["soundTile", "networkTile", "bluetoothTile", "quietTile"]) {
            for (const finger of [false, true])
                tags.push({ tag: `${tile} by ${finger ? "finger" : "mouse"}`, tile, finger });
        }
        return tags;
    }

    function test_the_second_press_of_a_double_click_on_a_tile_acts_on_nothing_in_the_level(data) {
        giveAreas(true);
        // One tile to a row, so every level stands at its tile's top edge, its first control under the tile.
        controls.wide = ["sound", "network", "bluetooth", "doNotDisturb", "battery", "session"];
        showSettled(0);
        const [, levelName] = areaPairs.find(([tile]) => tile === data.tile);
        const level = findChild(controls, levelName);
        const tile = control(data.tile);
        const before = whatWasAsked();
        pressAt(tile, tile.width / 2, tile.height / 2, data.finger);
        verify(level.open, "the first press opens it");
        const first = findChild(level, "back").nextItemInFocusChain(true);
        const box = tile.mapToItem(scene, 0, 0, tile.width, tile.height);
        const reach = first.mapToItem(scene, 0, 0, first.width, first.height);
        const top = Math.max(box.y, reach.y);
        const bottom = Math.min(box.y + box.height, reach.y + reach.height);
        const left = Math.max(box.x, reach.x);
        const right = Math.min(box.x + box.width, reach.x + reach.width);
        verify(top < bottom && left < right, `premise: the first control, ${first.objectName}, lies under its tile`);
        pressAt(scene, (left + right) / 2, (top + bottom) / 2, data.finger);
        verify(level.open, "the level stays");
        compare(whatWasAsked(), before, "and nothing in it acted");
        verify(!first.expanded, "no list opened");
    }

    function test_a_press_in_the_level_after_the_double_click_interval_acts() {
        giveAreas(true);
        showSettled(0);
        const tile = control("networkTile");
        const level = findChild(controls, "network");
        mouseClick(tile);
        verify(level.open && level.armed, "premise: the level holds back the second press");
        tryVerify(() => !level.armed, Application.styleHints.mouseDoubleClickInterval * 4, "the interval ends");
        const toggle = control("wifiSwitch");
        mouseClick(toggle);
        compare(wifiSwitches, [false], "a press then switches");
    }

    function test_a_level_opened_from_outside_stands_at_its_tile_in_the_common_height_and_keeps_it_while_its_content_changes() {
        giveAreas(true);
        controls.ownProcessId = 1000;
        Prefs.motion = "on";
        KeyboardHand.pressed();
        side.show(0);
        const level = findChild(controls, "sound");
        side.reveal(level);
        verify(findChild(side, "passage").arriving, "premise: the panel is coming in");
        verify(level.open && !growthOf(level).running, "it stands as the panel comes in");
        const tile = control("soundTile");
        const natural = shownAreas().map(([, name]) => findChild(controls, name).measure());
        fuzzyCompare(level.height, Math.max(...natural), 0.01, "in the common height");
        fuzzyCompare(level.y, Math.max(roomTop(), Math.min(tileTop(tile), roomBottom() - level.height)), 0.01, "at its tile");
        const box = ownBox(level);
        controls.streams = Array.from({ length: 9 }, (_, k) => stream(70 + k, { "application.name": `Player ${k + 1}` }, 0.5));
        waitForFrame(side);
        verify(level.naturalHeight > level.height, "premise: the content outgrew it");
        compare(ownBox(level), box, "its box stays while its content changes");
    }

    function test_a_level_follows_the_room_when_its_height_changes_while_it_stands() {
        giveAreas(true);
        const level = openFromTile("networkTile", "network");
        const levels = findChild(side, "levels");
        scene.height = 700;
        tryVerify(() => level.y + level.height <= roomBottom() + 0.01 && level.height <= levels.height, 1000, "inside the smaller room");
        verify(level.y >= roomTop() - 0.01);
        fuzzyCompare(level.y, Math.max(roomTop(), Math.min(tileTop(control("networkTile")), roomBottom() - level.height)), 0.01);
        scene.height = 1024;
        tryVerify(() => level.height >= level.naturalHeight - 0.01, 1000, "tall again");
    }

    function test_the_level_takes_the_focus_at_once_and_its_back_row_escape_and_left_give_it_back_to_the_tile() {
        giveSound(controls);
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        for (const way of ["back", "Escape", "Left"]) {
            ton.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            verify(inSound("outputDevice").activeFocus, `${way}: at once on the output select`);
            if (way === "back") {
                waitForFrame(side);
                mouseClick(inSound("back"));
            } else {
                keyClick(way === "Escape" ? Qt.Key_Escape : Qt.Key_Left);
            }
            verify(!level.open, `${way} closes it`);
            verify(ton.activeFocus, `${way}: the focus back on the tile`);
            verify(side.open, `${way}: the panel stays`);
        }
        keyClick(Qt.Key_Return);
        inSound("back").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(!level.open, "Space on the back row");
        verify(ton.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!side.open, "Escape on the tile closes the panel");
    }

    function test_tab_and_the_arrows_stay_in_the_head_and_the_level() {
        giveSound(controls);
        giveBluetooth(controls);
        const level = showLevel("sound");
        const stops = [findChild(side, "pivot"), inSound("back"), inSound("outputDevice"), inSound("outputMute"), inSound("outputVolume"), inSound("inputDevice"), inSound("inputMute"), inSound("inputVolume"), findChild(side, "close")];
        stops[0].forceActiveFocus(Qt.TabFocusReason);
        for (let k = 1; k < stops.length; k++) {
            keyClick(Qt.Key_Tab);
            verify(stops[k].activeFocus, `Tab to ${stops[k].objectName}`);
        }
        for (let k = stops.length - 2; k >= 0; k--) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
            verify(stops[k].activeFocus, `Shift+Tab to ${stops[k].objectName}`);
        }
        inSound("inputMute").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Down);
        verify(inSound("inputVolume").activeFocus, "↓ to the next in the level");
        inSound("back").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Up);
        verify(findChild(side, "pivot").activeFocus, "↑ from the back row to the head");
        verify(level.open);
    }

    function test_what_the_level_covers_is_out_of_reach_and_keeps_its_place_and_its_scroll() {
        giveSound(controls);
        giveBluetooth(controls);
        scene.height = 300;
        showSettled(0);
        const scroller = named("scroller");
        const dark = control("dark");
        const ton = control("soundTile");
        ton.forceActiveFocus(Qt.TabFocusReason);
        verify(scroller.contentY > 0, "scrolled to the tile");
        const contentY = scroller.contentY;
        const tonAt = ton.mapToItem(scene, 0, 0);
        const darkAt = dark.mapToItem(scene, 0, 0);
        keyClick(Qt.Key_Return);
        const level = findChild(controls, "sound");
        verify(level.open);
        waitForFrame(side);
        verify(!scroller.enabled, "the facet under it takes no focus, press, hover or wheel");
        for (const covered of [dark, ton, control("sessionTile")])
            verify(!covered.enabled, `${covered.objectName}: unavailable, to a screen reader too`);
        mouseMove(ton, ton.width / 2, ton.height / 2);
        verify(!ton.hovered, "nor does the pointer's hover");
        mouseWheel(scroller, 10, 10, 0, -120);
        compare(scroller.contentY, contentY, "nor the wheel");
        inSound("inputVolume").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(findChild(side, "close").activeFocus, "Tab passes over it");
        keyClick(Qt.Key_Down);
        verify(!side.within(scroller, side.Window.activeFocusItem), "and so do the arrows");
        inSound("back").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Escape);
        verify(ton.activeFocus);
        fuzzyCompare(scroller.contentY, contentY, 0.01, "the same scroll afterwards");
        const near = (point, other) => Math.abs(point.x - other.x) < 0.01 && Math.abs(point.y - other.y) < 0.01;
        verify(near(ton.mapToItem(scene, 0, 0), tonAt), "the same place");
        verify(near(dark.mapToItem(scene, 0, 0), darkAt));
        verify(scroller.enabled && dark.enabled);
    }

    function test_a_level_longer_than_its_room_scrolls() {
        giveSound(controls);
        controls.ownProcessId = 1000;
        controls.streams = Array.from({ length: 7 }, (_, k) => stream(70 + k, { "application.name": `Player ${k + 1}` }, 0.5));
        const level = showLevel("sound");
        compare(streamRows().length, 7);
        verify(level.contentHeight > level.height, "seven streams outgrow the room");
        verify(level.interactive, "so the level scrolls");
        inSound("inputVolume").forceActiveFocus(Qt.TabFocusReason);
        verify(level.contentY > 0, "the focus brings its control into view");
        verify(shownWhole(inSound("inputVolume"), level));
        compare(findChild(level, "ground").mapToItem(level, 0, 0), Qt.point(0, 0), "its ground does not scroll");
        compare(named("scroller").contentY, 0, "the facet under it stays");
    }

    function test_the_panel_going_or_another_facet_closes_the_level_at_once() {
        giveSound(controls);
        const level = showLevel("sound");
        Prefs.motion = "on";
        side.close();
        verify(findChild(side, "passage").leaving, "the panel goes");
        tryVerify(() => !side.open, Tokens.durationModerate * 4);
        verify(!level.open, "the level is gone with it");
        Prefs.motion = "off";
        showLevel("sound");
        findChild(side, "pivot").select(1);
        verify(!level.open, "another facet closes it at once");
        verify(findChild(side, "scroller").enabled);
        findChild(side, "pivot").select(0);
        verify(!level.open, "and it does not come back with steuerung");
    }

    // As the host's openAt does for the bar's "stumm" and "mikrofon an".
    function test_stumm_from_the_bar_opens_the_panel_with_the_level_of_ton_standing_or_opens_it_in_the_open_panel() {
        giveSound(controls);
        Prefs.motion = "on";
        const level = findChild(controls, "sound");
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(controls.places.sound);
        verify(findChild(side, "passage").arriving, "the panel comes in");
        verify(level.open, "with the level standing");
        verify(!growthOf(level).running, "not growing");
        verify(inSound("outputDevice").activeFocus);
        tryVerify(() => !findChild(side, "passage").arriving, Tokens.durationModerate * 4);
        side.reveal(findChild(controls, "session"));
        level.leave();
        verify(!level.open);
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(controls.places.sound);
        verify(level.open, "the open panel opens it");
        verify(growthOf(level).running && growthOf(level).item === level, "growing out of its tile");
        verify(!findChild(controls, "session").open, "in place of another level");
        verify(inSound("outputDevice").activeFocus);
    }

    // "stumm" in the bar once more while the level of ton stands, or grows: it stays as it shows, nothing jumps.
    function test_the_bar_asking_for_the_open_level_again_leaves_it_as_it_shows() {
        giveSound(controls);
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const levels = findChild(side, "levels");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(level.open && !growth.running);
        Prefs.motion = "on";
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(controls.places.sound);
        verify(level.open, "it stays open");
        verify(!growth.running, "and does not grow out of its tile again");
        compare(shownBox(level, levels), ownBox(level), "on its own box");
        verify(inSound("outputDevice").activeFocus, "with the focus on its first control");
        level.close();
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryVerify(() => growth.elapsed >= 0.4, Tokens.durationModerate * 4);
        growth.run.pause();
        const shows = shownBox(level, levels);
        side.reveal(controls.places.sound);
        verify(boxesApart(shownBox(level, levels), shows) < 0.01, `mid-growth it stays on the box it shows: ${shownBox(level, levels)} for ${shows}`);
        growth.run.resume();
    }

    // rekta.css:1324: a level's ground lies under its rows, as the panel's ground did.
    function test_a_standing_level_shows_its_rows_on_its_ground() {
        giveSound(controls);
        const level = showLevel("sound");
        const back = findChild(level, "back");
        const image = grabImage(side);
        const box = back.mapToItem(side, 0, 0, back.width, back.height);
        let ink = 0;
        for (let y = Math.ceil(box.y); y < Math.floor(box.y + box.height); y++) {
            for (let x = Math.ceil(box.x); x < Math.floor(box.x + box.width); x++)
                ink += Qt.colorEqual(image.pixel(x, y), Tokens.color.bg) ? 0 : 1;
        }
        verify(ink > 50, `the back row's words show on the ground: ${ink} px`);
    }

    // rekta.js grow() (:2251–2252): without a box to start on, or with nothing that shows to grow, it stands at once.
    function test_a_level_whose_tile_does_not_show_stands_at_once_and_a_tile_that_does_not_show_does_not_grow_back() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        ton.visible = false;
        level.show();
        verify(level.open && !growth.running, "no box to start on: it stands");
        compare(level.transform.length, 0);
        level.leave();
        verify(!level.open && !growth.running, "a tile that does not show does not grow back");
        compare(ton.transform.length, 1);
    }

    // As the host's openAt does for "nicht stören", "offline" or a banner's remedy while a level stands.
    function test_a_word_that_leads_to_a_place_while_a_level_stands_closes_that_level_and_opens_the_place() {
        giveSound(controls);
        const level = showLevel("sound");
        KeyboardHand.pressed();
        side.show(0);
        side.reveal(controls.places.doNotDisturb);
        verify(!level.open, "the level gives way");
        verify(findChild(controls, "quiet").open, "the place's level stands");
        verify(control("doNotDisturb").activeFocus, "its switch takes the focus");
        showLevel("sound");
        side.reveal(null);
        verify(!level.open, "revealing nothing closes it too");
        compare(named("scroller").contentY, 0, "the view at the top");
        verify(side.holds(side.Window.activeFocusItem), "the focus stays in the panel");
        verify(control("outputMute").activeFocus, "on its first control");
    }

    // As the host's openAt does without a place: a focus that was not in a level stays where it is.
    function test_revealing_nothing_leaves_a_focus_that_was_not_in_a_level_where_it_is() {
        giveSound(controls);
        showSettled(0);
        const dark = control("dark");
        dark.forceActiveFocus(Qt.TabFocusReason);
        side.reveal(null);
        verify(dark.activeFocus, "a focus in the facet stays");
        const level = showLevel("sound");
        const pivot = findChild(side, "pivot");
        pivot.forceActiveFocus(Qt.TabFocusReason);
        side.reveal(null);
        verify(!level.open, "the level gives way");
        verify(pivot.activeFocus, "a focus in the head stays while a level stood");
    }

    // Rekta's levels take Escape only from inside them (rekta.js:2345–2346); in the head it is the panel's.
    function test_escape_in_the_panels_head_while_a_level_stands_closes_the_panel() {
        giveSound(controls);
        for (const name of ["pivot", "close"]) {
            const level = showLevel("sound");
            findChild(side, name).forceActiveFocus(Qt.TabFocusReason);
            Tips.hide();
            keyClick(Qt.Key_Escape);
            verify(!side.open, `Escape on the ${name} closes the panel`);
            verify(!level.open, `${name}: and the level with it`);
        }
    }

    // The box a level stands on, in the room of the levels.
    function ownBox(level: var): rect {
        return Qt.rect(level.x, level.y, level.width, level.height);
    }

    // What moves a level out of its tile, or the tile back out of the level's box (Grow).
    function growthOf(level: var): var {
        return findChild(level, "growth");
    }

    // The animation timer's ticks, and its time as a growth started last (watchStarts).
    property var growthTicks: []
    property real growthStart: 0

    function lastTick(): real {
        return growthTicks[growthTicks.length - 1].time;
    }

    function watchStarts(growth: var) {
        growthTicks = Glide.ticks(testCase);
        growth.run.started.connect(() => testCase.growthStart = testCase.lastTick());
    }

    // The box an item shows in `frame`, its transforms included.
    function shownBox(item: var, frame: var): rect {
        return item.mapToItem(frame, 0, 0, item.width, item.height);
    }

    // How far two boxes lie apart at their farthest edge, in px.
    function boxesApart(one: rect, other: rect): real {
        return Math.max(Math.abs(one.x - other.x), Math.abs(one.y - other.y), Math.abs(one.x + one.width - other.x - other.width), Math.abs(one.y + one.height - other.y - other.height));
    }

    function boxBetween(from: rect, to: rect, share: real): rect {
        const at = (start, end) => start + (end - start) * share;
        return Qt.rect(at(from.x, to.x), at(from.y, to.y), at(from.width, to.width), at(from.height, to.height));
    }

    // How far two colours lie apart in their farthest channel, from 0 to 1.
    function coloursApart(one: color, other: color): real {
        return Math.max(Math.abs(one.r - other.r), Math.abs(one.g - other.g), Math.abs(one.b - other.b));
    }

    function colourBetween(from: color, to: color, share: real): color {
        const at = (start, end) => start + (end - start) * share;
        return Qt.rgba(at(from.r, to.r), at(from.g, to.g), at(from.b, to.b), 1);
    }

    // The colour an item shows now, kept: a colour read from a property follows it.
    function colourOf(item: var): color {
        const now = item.color;
        return Qt.rgba(now.r, now.g, now.b, now.a);
    }

    // Every frame of a growth: the share of its time, its share of the way, the box `item` shows in `frame`, the colour
    // of `fill` and how much of `content` shows.
    function recordGrowth(growth: var, item: var, frame: var, fill: var, content: var): var {
        const frames = [];
        growth.elapsedChanged.connect(() => frames.push({ elapsed: growth.elapsed, progress: growth.progress, box: shownBox(item, frame), fill: colourOf(fill), content: content.opacity }));
        return frames;
    }

    // The growth, watched by watchStarts, started on `box` in `fill`, and the item shows the box of the share it has reached:
    // no more than the timer has gone since. Frames may have gone by, and Qt counts from the tick before the start.
    function verifyStart(growth: var, item: var, frame: var, box: rect, fill: color, what: string) {
        verify(boxesApart(growth.from, box) < 0.01, `${what}: it starts on ${box}, not ${growth.from}`);
        verify(coloursApart(growth.fill, fill) < 1 / 255, `${what}: in ${fill}, not ${growth.fill}`);
        const gone = (lastTick() - growthStart) / growth.duration;
        verify(growth.elapsed <= gone + 0.01, `${what}: only just begun, at ${growth.elapsed} of its time after ${gone}`);
        verify(boxesApart(shownBox(item, frame), boxBetween(box, growth.to, growth.progress)) < 0.5, `${what}: shown there`);
    }

    // The frames on the way follow ease-base from `from` to `to` and from `fillFrom` to `fillTo`, with the content hidden
    // until resize-content-from of the time and then fading in evenly; a frame falls into each quarter of the time.
    function verifyGrowth(frames: var, from: rect, to: rect, fillFrom: color, fillTo: color, what: string) {
        const onTheWay = frames.filter(frame => frame.elapsed > 0 && frame.elapsed < 1);
        for (const quarter of [0, 0.25, 0.5, 0.75])
            verify(onTheWay.some(frame => frame.elapsed >= quarter && frame.elapsed < quarter + 0.25), `${what}: a frame from ${quarter * 100} % of the time on`);
        for (const frame of onTheWay) {
            const share = easeBase.valueForProgress(frame.elapsed);
            const at = `${what} at ${Math.round(frame.elapsed * 100)} % of the time`;
            verify(Math.abs(frame.progress - share) < 1e-3, `${at}: on ease-base, ${frame.progress} for ${share}`);
            verify(boxesApart(frame.box, boxBetween(from, to, share)) < 0.5, `${at}: the box between the two, ${frame.box}`);
            verify(coloursApart(frame.fill, colourBetween(fillFrom, fillTo, share)) < 1.5 / 255, `${at}: the fill between the two, ${frame.fill}`);
            const shows = Math.max(0, frame.elapsed - Geometry.resizeContentFrom) / (1 - Geometry.resizeContentFrom);
            verify(Math.abs(frame.content - shows) < 1e-3, `${at}: the content at ${frame.content}, ${shows} wanted`);
        }
    }

    // motion.md, "Growing into a level"; rekta.js go() and grow() (:2241–2315): the box and the fill the tile shows as it
    // is let go, its press on it, scaled to the level's own over duration-moderate on ease-base.
    function test_a_level_grows_from_the_box_its_tile_shows_to_its_own_on_ease_base_its_fill_turning_from_the_tiles_to_the_ground() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const levels = findChild(side, "levels");
        const growth = growthOf(level);
        watchStarts(growth);
        const dark = control("dark");
        const scroller = named("scroller");
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height);
        waitForFrame(side);
        const darkAt = shownBox(dark, scene);
        const ticks = Glide.ticks(testCase);
        mousePress(ton, ton.width * 0.75, ton.height * 0.25);
        tryVerify(() => ton.sink === 1, 1000, "the tile sinks while it is held");
        verify(!level.open, "and opens nothing yet");
        const pressed = shownBox(ton, levels);
        verify(pressed.width < ton.width - 1 && pressed.height < ton.height - 1, `it shows smaller, sunk: ${pressed}`);
        const since = Date.now();
        mouseRelease(ton, ton.width * 0.75, ton.height * 0.25);
        verify(level.open, "let go, it opens");
        verify(growth.running && growth.item === level, "growing");
        const ground = findChild(level, "ground");
        const content = findChild(level, "content");
        verifyStart(growth, level, levels, pressed, Tokens.color.surface, "on the box and in the fill the tile shows, its press on it");
        compare(content.opacity, 0, "its rows hidden");
        const scales = Glide.record(growth.size, "xScale");
        const frames = recordGrowth(growth, level, levels, ground, content);
        const covered = [];
        growth.elapsedChanged.connect(() => covered.push(shownBox(dark, scene)));
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        const own = ownBox(level);
        verifyGrowth(frames, pressed, own, Tokens.color.surface, Tokens.color.bg, "growing");
        const stray = Glide.strayOf([{ steps: scales, from: pressed.width / level.width, to: 1 }], Tokens.durationModerate, easeBase, since, ticks);
        verify(stray < 0.03, `over duration-moderate: strays ${stray}`);
        verify(covered.every(at => boxesApart(at, darkAt) < 0.01), "what it grows over stays where it was");
        compare(shownBox(level, levels), own, "on its own box at the end");
        compare(level.transform.length, 0, "with nothing left on it");
        compare(level.z, 0);
        compare(ground.color, Tokens.color.bg);
        compare(content.opacity, 1);
    }

    // rekta.js out() (:2316–2324): the level is gone at once; the tile starts on the level's box in the ground and scales
    // to its own, its words fading in over the last 45 %, over the rest of the facet, which stands still.
    function test_leaving_a_level_it_is_gone_at_once_and_its_tile_grows_back_from_the_levels_box_over_what_stood_there() {
        giveSound(controls);
        scene.height = 300;
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const scroller = named("scroller");
        ton.forceActiveFocus(Qt.TabFocusReason);
        verify(scroller.contentY > 0, "the facet scrolled to the tile");
        keyClick(Qt.Key_Return);
        verify(level.open);
        Prefs.motion = "on";
        const growth = growthOf(level);
        watchStarts(growth);
        const grid = ton.parent;
        const rest = Qt.rect(ton.x, ton.y, ton.width, ton.height);
        const levelBox = shownBox(level, grid);
        const dark = control("dark");
        const darkAt = shownBox(dark, scene);
        const contentY = scroller.contentY;
        const ticks = Glide.ticks(testCase);
        const since = Date.now();
        keyClick(Qt.Key_Escape);
        verify(!level.open && !level.visible, "the level is gone at once");
        verify(ton.activeFocus, "the focus on the tile at once");
        verify(growth.running && growth.item === ton, "the tile grows back");
        const fill = findChild(ton, "fill");
        const face = findChild(ton, "face");
        verifyStart(growth, ton, grid, levelBox, Tokens.color.bg, "on the level's box, in the ground");
        verify(face.opacity === 0 && ton.contentOpacity === 0, "its icon and words hidden");
        verify(Array.from(grid.children).every(tile => tile === ton || tile.z < ton.z), "over the other tiles");
        verify(ton.transform.length === 2 && ton.transform[0] === growth.size && ton.transform[1] === growth.shift, "its press aside while it grows");
        const scales = Glide.record(growth.size, "yScale");
        const frames = recordGrowth(growth, ton, grid, fill, face);
        const covered = [];
        growth.elapsedChanged.connect(() => covered.push({ at: shownBox(dark, scene), contentY: scroller.contentY }));
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        verifyGrowth(frames, levelBox, rest, Tokens.color.bg, Tokens.color.surface, "growing back");
        const stray = Glide.strayOf([{ steps: scales, from: levelBox.height / ton.height, to: 1 }], Tokens.durationModerate, easeBase, since, ticks);
        verify(stray < 0.03, `over duration-moderate: strays ${stray}`);
        verify(covered.length > 0 && covered.every(frame => boxesApart(frame.at, darkAt) < 0.01 && Math.abs(frame.contentY - contentY) < 0.01), "what it covered stood still all along");
        verify(boxesApart(shownBox(ton, grid), rest) < 0.01, "at rest on its own box");
        compare(ton.transform.length, 1, "its own press back on it");
        compare(ton.z, 0);
        compare(fill.color, Tokens.color.surface);
        compare(ton.contentOpacity, 1);
        compare(ton.fillFrom, Qt.rgba(0, 0, 0, 0));
    }

    // A newer change starts from what shows (rekta.js:2256, :2307, :2319): Escape mid-growth, and a press while the tile
    // grows back; the keys never wait for the motion (states.md:394–396).
    function test_escape_mid_growth_shrinks_from_the_box_and_fill_that_show_and_a_press_mid_way_back_grows_from_the_tiles() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const levels = findChild(side, "levels");
        const grid = ton.parent;
        const growth = growthOf(level);
        watchStarts(growth);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(growth.running);
        verify(inSound("outputDevice").activeFocus, "the focus in the level at once");
        keyClick(Qt.Key_Tab);
        verify(inSound("outputMute").activeFocus, "and the keys act at once");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(inSound("outputDevice").activeFocus);
        tryVerify(() => growth.elapsed >= 0.4, Tokens.durationModerate * 4);
        growth.run.pause();
        const wayBack = growth.progress;
        verify(wayBack > 0.25 && wayBack < 1, "premise: past duration-press");
        const levelShows = shownBox(level, grid);
        const levelFill = colourOf(findChild(level, "ground"));
        verify(levelShows.width < levels.width - 10 && coloursApart(levelFill, Tokens.color.bg) > 1 / 255, "still growing");
        keyClick(Qt.Key_Escape);
        verify(!level.open, "Escape mid-way");
        verify(ton.activeFocus, "the focus on the tile at once");
        verify(growth.running && growth.item === ton, "the tile grows back");
        verifyStart(growth, ton, grid, levelShows, levelFill, "from the box and the fill the level showed, without a jump");
        fuzzyCompare(growth.duration, wayBack * Tokens.durationModerate, 1e-6, "in the share of the time it had come");
        tryVerify(() => growth.elapsed >= 0.3, Tokens.durationModerate * 4);
        growth.run.pause();
        const tileShows = shownBox(ton, levels);
        const tileFill = colourOf(findChild(ton, "fill"));
        verify(tileShows.width > ton.width + 10 && coloursApart(tileFill, Tokens.color.surface) > 1 / 255, "still growing back");
        keyClick(Qt.Key_Return);
        verify(level.open, "a press mid-way back opens it again");
        verify(inSound("outputDevice").activeFocus);
        verify(growth.running && growth.item === level);
        verifyStart(growth, level, levels, tileShows, tileFill, "from the box and the fill the tile showed");
        compare(ton.transform.length, 1, "the tile at rest under it");
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        compare(shownBox(level, levels), ownBox(level));
    }

    // motion.md:325 and states.md:397–398: the level stands at once, and so does the tile on the way back.
    function test_under_reduced_motion_the_level_stands_at_once_and_so_does_its_tile_on_the_way_back() {
        const sound = giveSound(controls);
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const levels = findChild(side, "levels");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(level.open && !growth.running, "it stands at once");
        compare(shownBox(level, levels), ownBox(level));
        compare(findChild(level, "ground").color, Tokens.color.bg);
        compare(findChild(level, "content").opacity, 1);
        verify(inSound("outputDevice").activeFocus, "with the focus in it");
        sound.speakers.audio.muted = true;
        keyClick(Qt.Key_Escape);
        verify(!level.open && !growth.running, "and the tile at once on the way back");
        compare(ton.transform.length, 1);
        compare(findChild(ton, "fill").color, Tokens.color.surface);
        compare(ton.contentOpacity, 1);
        verify(ton.activeFocus, "with the focus");
        compare(stateOf("soundTile"), "stumm", "and the word the level set");
    }

    // tiles.md:212–216 and motion.md:152: a tile that opens sinks while it is held; it grows when it is let go, a finger
    // and the space bar too, Enter as it goes down.
    function test_the_tile_sinks_while_held_and_grows_into_its_level_only_as_a_pointer_a_finger_or_space_lets_go_and_at_once_on_enter() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        const scroller = named("scroller");
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height);
        waitForFrame(side);
        const again = () => {
            level.close();
            ton.forceActiveFocus(Qt.TabFocusReason);
            tryVerify(() => ton.sink === 0, 1000);
        };
        mousePress(ton);
        tryVerify(() => ton.sink === 1, 1000, "a pointer sinks it");
        verify(!level.open, "held, it opens nothing");
        mouseRelease(ton);
        verify(level.open && growth.running, "let go, it grows");
        again();
        const at = ton.mapToItem(scene, ton.width / 2, ton.height / 2);
        const touch = touchEvent(scene);
        touch.press(0, scene, at.x, at.y).commit();
        tryVerify(() => ton.sink === 1, 1000, "a finger sinks it");
        verify(!level.open);
        touch.release(0, scene, at.x, at.y).commit();
        verify(level.open && growth.running, "lifted, it grows");
        again();
        keyPress(Qt.Key_Space);
        tryVerify(() => ton.sink === 1, 1000, "the space bar sinks it");
        verify(!level.open);
        keyRelease(Qt.Key_Space);
        verify(level.open && growth.running, "released, it grows");
        again();
        keyPress(Qt.Key_Return);
        verify(level.open && growth.running, "Enter grows it as it goes down");
        keyRelease(Qt.Key_Return);
    }

    // The room below the head cuts the level off (rekta.css:1267, :1302): growing from a tile that shows only in part
    // under the head, nothing of it reaches the pivot, and the close button over it takes a press.
    function test_a_level_growing_from_a_tile_under_the_head_paints_nothing_over_the_head_and_the_close_button_takes_a_press() {
        giveSound(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        scene.height = 420;
        showSettled(0);
        const scroller = named("scroller");
        const ton = control("soundTile");
        const levels = findChild(side, "levels");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        scroller.contentY = ton.mapToItem(scroller.contentItem, 0, 0).y + Tokens.spaceL;
        waitForFrame(side);
        verify(ton.mapToItem(levels, 0, 0).y < 0, "the tile's top lies under the head");
        const ground = findChild(side, "ground");
        const head = ground.mapToItem(side, 0, 0, ground.width, levels.y);
        const before = grabImage(side);
        Prefs.motion = "on";
        mouseClick(ton, ton.width / 2, ton.height - Tokens.spaceM);
        verify(growth.running, "it grows");
        growth.run.pause();
        verify(shownBox(level, levels).y < 0, "from a box that starts above the room");
        waitForFrame(side);
        const during = grabImage(side);
        let changed = 0;
        for (let y = Math.ceil(head.y); y < Math.floor(head.y + head.height); y++) {
            for (let x = Math.ceil(head.x); x < Math.floor(head.x + head.width); x++)
                changed += Qt.colorEqual(before.pixel(x, y), during.pixel(x, y)) ? 0 : 1;
        }
        compare(changed, 0, "the head as it was");
        growth.run.resume();
        mouseClick(findChild(side, "close"));
        verify(findChild(side, "passage").leaving, "the close button takes the press mid-growth");
    }

    // Another facet mid-way ends the motion at once; the panel going lets it run on and has it at rest once gone, so the
    // grid stands without a trace when the panel comes back.
    function test_another_facet_ends_the_growing_at_once_and_the_panel_going_has_it_at_rest_once_it_has_gone() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        const pivot = findChild(side, "pivot");
        const atRest = () => !growth.running && growth.item === null && ton.transform.length === 1 && ton.z === 0 && level.transform.length === 0 && ton.contentOpacity === 1 && level.contentOpacity === 1 && ton.fillFrom.a === 0 && level.fillFrom.a === 0;
        const growTon = () => {
            ton.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Return);
            verify(growth.running && growth.item === level);
        };
        const back = () => {
            Prefs.motion = "off";
            pivot.select(0);
            Prefs.motion = "on";
        };
        growTon();
        pivot.select(1);
        verify(!level.open && atRest(), "another facet mid-growth: at rest at once");
        back();
        growTon();
        keyClick(Qt.Key_Escape);
        verify(growth.running && growth.item === ton);
        pivot.select(1);
        verify(atRest(), "and mid-way back");
        back();
        growTon();
        side.close();
        verify(findChild(side, "passage").leaving && growth.running, "the growing goes on while the panel goes");
        tryVerify(() => !side.open, Tokens.durationModerate * 4);
        verify(!level.open && atRest(), "at rest once it has gone");
        showSettled(0);
        growTon();
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        keyClick(Qt.Key_Escape);
        verify(growth.item === ton);
        keyClick(Qt.Key_Escape);
        verify(findChild(side, "passage").leaving, "Escape on the tile mid-way back closes the panel");
        tryVerify(() => !side.open, Tokens.durationModerate * 4);
        verify(atRest(), "the tile at rest once it has gone");
        showSettled(0);
        verify(atRest() && !level.open, "the grid as it was when the panel comes back");
        compare(findChild(ton, "fill").color, Tokens.color.surface);
    }

    function test_a_level_asked_to_stand_while_its_tile_grows_back_stands_over_the_tile_at_rest() {
        giveSound(controls);
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        Prefs.motion = "on";
        keyClick(Qt.Key_Escape);
        verify(growth.running && growth.item === ton, "the tile grows back");
        level.stand();
        verify(level.open && !growth.running, "the level stands");
        compare(ton.transform.length, 1, "the tile at rest under it");
        compare(ton.fillFrom, Qt.rgba(0, 0, 0, 0));
        compare(ton.contentOpacity, 1);
        verify(inSound("outputDevice").activeFocus, "with the focus in it");
    }

    function test_every_area_grows_out_of_its_tile_and_back_with_the_focus_and_names_as_before_data() {
        return [["soundTile", "sound"], ["networkTile", "network"], ["bluetoothTile", "bluetooth"], ["batteryTile", "battery"]].map(([tile, level]) => ({ tag: level, tile, level }));
    }

    function test_every_area_grows_out_of_its_tile_and_back_with_the_focus_and_names_as_before(data) {
        giveSound(controls);
        giveNetworks(controls);
        giveBluetooth(controls);
        giveBattery(controls);
        giveDisplays(controls);
        scene.height = 1000;
        showSettled(0);
        Prefs.motion = "on";
        const tile = control(data.tile);
        const level = findChild(controls, data.level);
        const levels = findChild(side, "levels");
        const grid = tile.parent;
        const growth = growthOf(level);
        watchStarts(growth);
        tile.forceActiveFocus(Qt.TabFocusReason);
        const name = tile.Accessible.name;
        const levelName = level.Accessible.name;
        const shows = shownBox(tile, levels);
        const rest = Qt.rect(tile.x, tile.y, tile.width, tile.height);
        keyClick(Qt.Key_Return);
        verify(level.open && growth.running && growth.item === level, "it grows");
        verifyStart(growth, level, levels, shows, tile.fillColor, "out of its tile");
        verify(level.isMine(level.Window.activeFocusItem), "with the focus in it at once");
        compare(level.Accessible.name, levelName, "named as before");
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        compare(shownBox(level, levels), ownBox(level));
        const levelBox = shownBox(level, grid);
        keyClick(Qt.Key_Escape);
        verify(!level.open && growth.running && growth.item === tile, "the tile grows back");
        verifyStart(growth, tile, grid, levelBox, Tokens.color.bg, "from the level's box");
        verify(tile.activeFocus, "with the focus at once");
        compare(tile.Accessible.name, name, "read as before");
        tryVerify(() => !growth.running, Tokens.durationModerate * 4);
        verify(boxesApart(shownBox(tile, grid), rest) < 0.01, "at rest");
    }

    // Where a tile growing back is laid out counts for the focus, not the box it shows for a moment.
    function test_the_focus_coming_back_to_a_tile_while_it_grows_back_leaves_the_facet_where_it_was() {
        giveSound(controls);
        scene.height = 500;
        showSettled(0);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const scroller = named("scroller");
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        Prefs.motion = "on";
        const contentY = scroller.contentY;
        keyClick(Qt.Key_Escape);
        const growth = growthOf(level);
        verify(growth.running && growth.item === ton, "the tile grows back");
        keyClick(Qt.Key_Tab);
        verify(!ton.activeFocus, "Tab leaves the grid");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(ton.activeFocus && growth.running, "and Shift+Tab comes back while the tile still grows");
        verify(Math.abs(scroller.contentY - contentY) < 0.01, `the facet stays: ${scroller.contentY} for ${contentY}`);
    }

    // The growing as a person sees it, in both themes: the level out of its tile at 0, 25, 50, 75 and 100 % of the time,
    // and below the tile back out of the level at the same steps.
    function test_contact_sheet_of_a_level_growing_out_of_its_tile_and_back_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const steps = [0, 0.25, 0.5, 0.75, 1];
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            Prefs.motion = "off";
            const sheet = createTemporaryObject(growSheetComponent, testCase);
            testCase.width = sheet.width;
            testCase.height = sheet.height;
            const frames = Array.from(sheet.children[0].children).filter(child => child.objectName === "frame");
            compare(frames.length, 10);
            const levels = frames.map(frame => {
                const panel = findChild(frame, "panel");
                giveSound(panel.controls);
                KeyboardHand.pressed();
                panel.show(0);
                verify(!findChild(panel, "scroller").interactive, "all of it in sight");
                return findChild(panel.controls, "sound");
            });
            levels.slice(5).forEach(level => level.stand());
            waitForRendering(sheet);
            Prefs.motion = "on";
            levels.forEach((level, k) => {
                if (k < 5)
                    level.show();
                else
                    level.leave();
                const growth = growthOf(level);
                growth.run.pause();
                growth.elapsed = steps[k % 5];
                growth.progress = easeBase.valueForProgress(steps[k % 5]);
            });
            waitForFrame(sheet);
            grabImage(sheet).save(`panel-grow-sheet-${theme}.png`);
            levels.forEach(level => growthOf(level).complete());
            Prefs.motion = "off";
            sheet.destroy();
        }
    }

    // rekta.css:1324, motion.md:325: what the level grows over stays where it was and shows unchanged beside its box,
    // but for a part the standing level will cut off.
    // Tall enough for the grid to stand well below the panel's head.
    function test_what_a_level_grows_over_shows_unchanged_beside_it_while_it_grows() {
        testCase.height = 960;
        scene.height = 900;
        giveSound(controls);
        showSettled(0);
        const scroller = named("scroller");
        scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height);
        waitForFrame(side);
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const levels = findChild(side, "levels");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        waitForFrame(side);
        const before = grabImage(side);
        Prefs.motion = "on";
        keyClick(Qt.Key_Return);
        tryVerify(() => growth.elapsed >= 0.25, Tokens.durationModerate * 4);
        growth.run.pause();
        waitForFrame(side);
        const during = grabImage(side);
        const room = levels.mapToItem(side, 0, 0, levels.width, levels.height);
        const box = level.mapToItem(side, 0, 0, level.width, level.height);
        verify(box.y - room.y > 100, `the box has room above it: ${box}`);
        const cut = blockParts().filter(part => part.opacity === 0).map(part => part.mapToItem(side, 0, 0, part.width, part.height));
        let compared = 0;
        let changed = 0;
        for (let y = Math.ceil(room.y); y < Math.floor(box.y) - 2; y++) {
            if (cut.some(part => y >= part.y - 1 && y <= part.y + part.height + 1))
                continue;
            for (let x = Math.ceil(room.x); x < Math.floor(room.x + room.width); x++) {
                compared++;
                changed += Qt.colorEqual(before.pixel(x, y), during.pixel(x, y)) ? 0 : 1;
            }
        }
        verify(compared > 10000);
        compare(changed, 0, "the facet above the growing box as it was");
        growth.run.resume();
    }

    // The dense case of ton: its level with three streams between the output and the input, so the eye finds where the input
    // begins.
    function test_contact_sheet_of_ton_with_three_streams_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const contact = createTemporaryObject(contactComponent, testCase);
            contact.height = 800;
            const panel = findChild(contact, "panel");
            giveSound(panel.controls);
            giveStreams(panel.controls);
            KeyboardHand.pressed();
            panel.show(0);
            panel.reveal(findChild(panel.controls, "sound"));
            waitForRendering(contact);
            tryVerify(() => shownRows(findChild(contact, "sound")).filter(row => row.objectName === "stream").length === 3);
            grabImage(contact).save(`panel-sound-sheet-${theme}.png`);
            verify(findChild(contact, "inputDeviceLabel").mapToItem(contact, 0, 0).y + findChild(contact, "inputDeviceLabel").height <= contact.height, theme);
            contact.destroy();
        }
    }

    // The panel follows the one current theme and density, so the contact sheet is drawn once per pair. On a screen 1440
    // px high it holds all it has without scrolling: the grid at its foot, the free space above it; then the level of ton
    // stands over it, its output select open, then the levels of "nicht stören" for an hour and of sitzung; the
    // level of netz with the joined network, one that failed, one on its way and the cable, then all networks chosen in
    // place and the password sheet over them; the level of bluetooth with devices connected, on their way and not, then
    // all devices chosen in place.
    function test_contact_sheet_of_the_panel_in_both_themes_and_densities() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        testCase.height = 1440;
        for (const theme of ContactSheets.colourSets) {
            for (const density of ["compact", "comfortable"]) {
                useColours(theme);
                Prefs.density = density;
                const contact = createTemporaryObject(contactComponent, testCase, { height: 1440 - Tokens.appbarHeight });
                const panel = findChild(contact, "panel");
                panel.controls.hasPerformanceProfile = true;
                const sound = giveSound(panel.controls);
                sound.speakers.audio.volume = 0.62;
                sound.microphone.audio.muted = true;
                giveDisplays(panel.controls);
                const networks = giveNetworks(panel.controls);
                panel.controls.wiredDevice = createTemporaryObject(wiredDeviceComponent, testCase);
                giveBluetooth(panel.controls).speaker.state = Controls.Connecting;
                givePairedDevices(panel.controls, 7);
                panel.controls.userName = "robin";
                panel.controls.quiet.clock = () => Date.UTC(2026, 10, 8, 13, 0);
                panel.controls.quiet.zoneOffset = () => 60;
                panel.controls.quiet.choose("hour");
                KeyboardHand.pressed();
                panel.show(0);
                waitForRendering(contact);
                verify(!findChild(panel, "scroller").interactive, `${theme} ${density}: no scroll`);
                grabImage(contact).save(`panel-sheet-${theme}-${density}.png`);
                findChild(contact, "soundTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                verify(findChild(contact, "outputDevice").activeFocus);
                grabImage(contact).save(`panel-level-sheet-${theme}-${density}.png`);
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-select-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "outputDevice").expanded);
                keyClick(Qt.Key_Escape);
                keyClick(Qt.Key_Escape);
                verify(findChild(contact, "soundTile").activeFocus);
                findChild(contact, "quietTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-quiet-level-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "quiet").open);
                keyClick(Qt.Key_Escape);
                findChild(contact, "sessionTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-session-level-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "session").open);
                keyClick(Qt.Key_Escape);
                findChild(contact, "networkTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                verify(findChild(contact, "wifiSwitch").activeFocus);
                networks.office.connect();
                networks.office.stateChanging = false;
                networks.office.connectionFailed(Controls.WifiAuthTimeout);
                networks.guest.stateChanging = true;
                waitForRendering(contact);
                grabImage(contact).save(`panel-wifi-level-sheet-${theme}-${density}.png`);
                findChild(contact, "allNetworks").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-networks-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "networks").open);
                keyClick(Qt.Key_Down);
                keyClick(Qt.Key_Down);
                keyClick(Qt.Key_Down);
                keyClick(Qt.Key_Down);
                keyClick(Qt.Key_Return);
                typeText("pass");
                waitForRendering(contact);
                grabImage(contact).save(`panel-wifi-password-sheet-${theme}-${density}.png`);
                const passwordSheet = findChild(panel, "passwordSheet");
                verify(passwordSheet.open, `${theme} ${density}`);
                passwordSheet.close("cancel");
                keyClick(Qt.Key_Escape);
                keyClick(Qt.Key_Escape);
                verify(findChild(contact, "networkTile").activeFocus, `${theme} ${density}`);
                findChild(contact, "bluetoothTile").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-bluetooth-level-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "bluetoothSwitch").activeFocus);
                findChild(contact, "allDevices").forceActiveFocus();
                keyClick(Qt.Key_Return);
                waitForRendering(contact);
                grabImage(contact).save(`panel-devices-sheet-${theme}-${density}.png`);
                verify(findChild(contact, "bluetoothDevices").open);
                verify(panel.open, `${theme} ${density}`);
                contact.destroy();
            }
        }
        testCase.height = 720;
    }

    function test_a_level_turned_round_again_and_again_takes_only_the_share_of_the_way_left() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        let left = 1;
        for (const key of [Qt.Key_Escape, Qt.Key_Return, Qt.Key_Escape]) {
            growth.run.pause();
            growth.progress = 0.5;
            left = 1 - left * (1 - growth.progress);
            keyClick(key);
            verify(growth.running);
            fuzzyCompare(growth.duration, TurnRound.timeFor(Tokens.durationModerate, left), 1e-6, `${left} of the way is left`);
        }
    }

    function test_its_opener_pressed_again_while_it_leaves_calls_it_back_and_once_more_sends_it_away() {
        showSettled(0);
        Prefs.motion = "on";
        const passage = findChild(side, "passage");
        side.toggle(0);
        verify(passage.leaving);
        passage.pause();
        side.entry = 0.6;
        side.toggle(0);
        verify(side.open && passage.arriving, "called back");
        side.toggle(0);
        verify(passage.leaving, "and sent away again");
        tryVerify(() => !side.open, 2000);
    }

    function test_closed_again_while_it_leaves_it_goes_on_as_it_was() {
        showSettled(0);
        Prefs.motion = "on";
        const passage = findChild(side, "passage");
        side.close();
        passage.pause();
        side.entry = 0.6;
        side.close();
        verify(passage.paused, "not set off anew");
        compare(passage.duration, Tokens.durationShort);
        passage.resume();
        tryVerify(() => !side.open, 2000);
    }

    function test_after_a_level_has_closed_as_it_grew_the_next_one_grows_over_its_whole_time() {
        giveSound(controls);
        showSettled(0);
        Prefs.motion = "on";
        const ton = control("soundTile");
        const level = findChild(controls, "sound");
        const growth = growthOf(level);
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        growth.run.pause();
        growth.progress = 0.5;
        level.close();
        ton.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(growth.duration, Tokens.durationModerate);
    }
}
