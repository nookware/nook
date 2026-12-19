// The control center: everything extra, in the launcher's style, above the clock on the bar's right.
//   [ cal ]    the month (today, days with events marked) and the events of a day / the next ones
//   [ audio ]  output and input device, volume, mute, a mixer per app
//   [ net ]    wired links and their profiles, VPNs (both bin/nook-wired), wifi on/off and networks
//   [ bt ]     bluetooth on/off, scan, devices with connect and battery
//   [ apps ]   background apps (the tray) as a list, and what's playing
//   [ wx ]     the weather: now, the next hours, three days, the place (bin/nook-feed weather)
//   [ nook ]   what the bar and the desktop show (Settings.qml), homelab hosts
// Opened from the bar (a click on the clock, right-click λ nook → nook), SUPER A (last tab),
// SUPER C (cal), SUPER N (net), SUPER ⇧ B (bt), SUPER W (wx), or IPC:
//   qs -c nook ipc call control toggle cal|audio|net|bt|apps|wx|nook   … control last
//
// All of it works from the keyboard: ↑↓ (or j k) move the focus, ⏎ / space press, ←→ change a
// level, del forgets / removes, m opens a tray app's menu, tab ⇧tab or 1‥7 switch tabs, esc closes.
// Each focusable part has a navKey; rows are rebuilt whenever their list changes (wifi signal,
// nmcli polls), and a rebuilt row with the focused key takes the focus back.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Scope {
    id: root
    readonly property real k: 1.4           // size of the whole panel: fonts, rows, widths
    // 0 → 1 while it opens, 1 → 0 while it closes; the window stays mapped until it is 0
    property real shown: Ui.controlOpen ? 1 : 0
    Behavior on shown {
        NumberAnimation {
            duration: Ui.controlOpen ? 220 : 160
            easing.type: Ui.controlOpen ? Easing.OutCubic : Easing.InCubic
        }
    }

    readonly property var tabs: [
        { id: "cal",   hue: Theme.gold },
        { id: "audio", hue: Theme.rose },
        { id: "net",   hue: Theme.aqua },
        { id: "bt",    hue: Theme.cyan },
        { id: "apps",  hue: Theme.amber },
        { id: "wx",    hue: Theme.gold },
        { id: "nook",  hue: Theme.cream }
    ]

    IpcHandler {
        target: "control"
        function toggle(tab: string): void { Ui.openControl(tab || Ui.controlTab) }
        function last(): void { Ui.toggleControl() }
        function close(): void { Ui.controlOpen = false }
        function rescan(): void { nm.running = true }
    }

    // ── audio: nodes by kind ──
    // Sorted by audio / isSink / isStream, not properties["media.class"]: properties stay empty
    // until a node is tracked, and only sorted nodes got tracked, so the lists only ever held
    // what the bar happened to track (the default sink): no mics, no apps, one output.
    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks:   nodes.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: nodes.filter(n => n.audio && !n.isSink && !n.isStream)
    readonly property var streams: nodes.filter(n => n.audio && n.isSink && n.isStream)
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
            .filter(n => n).concat(root.sinks, root.sources, root.streams)
    }
    function label(n) { return n?.nickname || n?.description || n?.name || "?" }
    function appName(n) {
        const p = n?.properties ?? {};
        return (p["application.name"] || p["node.name"] || n?.name || "app").toLowerCase();
    }

    // ── wired links and profiles: Quickshell's network module only knows wifi, so bin/nook-wired
    //    asks nmcli. A profile bound to a MAC / interface goes to its own adapter, any other one to
    //    wiredTarget (the [on <dev>] button cycles through the adapters with a cable). ──
    readonly property string wiredBin: Quickshell.env("HOME") + "/.local/bin/nook-wired"
    property var wired: []                // {dev, state, profile, mac, cable}
    property var profiles: []             // {uuid, name, active, bound, method, address}
    property var vpns: []                 // {uuid, name, kind, state, full: ["ipv4", "ipv6"], endpoint, address}
    property string wiredTarget: ""
    property string wiredBusy: ""         // uuid being switched
    readonly property var cabled: root.wired.filter(d => d.cable)
    readonly property string target: root.cabled.some(d => d.dev === root.wiredTarget) ? root.wiredTarget
        : (root.cabled.find(d => d.state === "connected") ?? root.cabled[0])?.dev ?? ""
    function cycleTarget() {
        const i = root.cabled.findIndex(d => d.dev === root.target);
        if (root.cabled.length) root.wiredTarget = root.cabled[(i + 1) % root.cabled.length].dev;
    }
    function profileNote(p) {
        const ip = p.method === "auto" ? "dhcp" : p.method === "manual" ? (p.address || "static") : p.method === "disabled" ? "no ipv4" : p.method;
        if (root.wiredBusy === p.uuid) return "switching…  " + ip;
        if (p.active) return "on " + p.active + "  " + ip;
        if (p.bound === "missing") return "adapter not here  " + ip;
        return (p.bound ? "→ " + p.bound + "  " : "") + ip;
    }
    function vpnNote(v) {
        const traffic = v.full.length === 2 ? "all traffic" : v.full.length ? "all " + v.full[0] : "split";
        if (root.wiredBusy === v.uuid) return "switching…  " + traffic;
        if (v.state === "activating") return "connecting…  " + traffic;
        if (v.state === "activated") return "on  " + traffic + (v.address ? "  " + v.address : "");
        return v.kind + "  " + traffic;
    }
    // VPNs go through nook-wired too: up / down by uuid, no adapter
    function vpnToggle(v) {
        if (root.wiredBusy !== "") return;
        root.netError = "";
        root.wiredBusy = v.uuid;
        wiredAct.command = [root.wiredBin, v.state === "" ? "up" : "down", v.uuid];
        wiredAct.running = true;
    }
    function wiredProfile(p) {
        root.netError = "";
        root.wiredBusy = p.uuid;
        wiredAct.command = p.active ? [root.wiredBin, "down", p.uuid] : [root.wiredBin, "up", p.uuid].concat(root.target ? [root.target] : []);
        wiredAct.running = true;
    }
    Process {
        id: nm
        command: [root.wiredBin, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(this.text);
                    root.wired = j.devices;
                    root.profiles = j.profiles;
                    root.vpns = j.vpns ?? [];
                } catch (e) {}
            }
        }
    }
    Process {
        id: wiredAct
        stderr: StdioCollector { onStreamFinished: if (this.text.trim() !== "") root.netError = this.text.trim().replace(/^nook-wired: /, "") }
        onExited: { root.wiredBusy = ""; nm.running = true }
    }
    Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: Ui.controlOpen && Ui.controlTab === "net"; onTriggered: nm.running = true }

    // tray items that only have a menu (Ayatana ones say so nowhere; nook-tray-menuonly checks D-Bus)
    property var trayMenuOnly: []
    Process {
        id: trayProbe
        command: ["nook-tray-menuonly"]
        stdout: StdioCollector { onStreamFinished: root.trayMenuOnly = this.text.split("\n").filter(l => l !== "") }
    }
    Timer { interval: 10000; repeat: true; triggeredOnStart: true; running: Ui.controlOpen && Ui.controlTab === "apps"; onTriggered: trayProbe.running = true }
    Connections { target: SystemTray.items; ignoreUnknownSignals: true; function onValuesChanged() { trayProbe.running = true } }

    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNets: (wifiDev?.networks?.values ?? []).slice()
        .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))

    // wifi scans while the net tab is open
    Binding {
        when: root.wifiDev !== null
        target: root.wifiDev
        property: "scannerEnabled"
        value: Ui.controlOpen && Ui.controlTab === "net"
    }
    function nmcli(args) { Quickshell.execDetached(["sh", "-c", "nmcli \"$@\" >/dev/null 2>&1; qs -c nook ipc call control rescan", "nmcli"].concat(args)) }
    // Quickshell 0.3 renamed the network enums and added connectionFailed / connectWithPsk;
    // 0.2 (Fedora's package) has NetworkState, nmReason and no psk call. Both are handled.
    readonly property var netState: typeof ConnectionState !== "undefined" ? ConnectionState : NetworkState
    readonly property var failReason: typeof ConnectionFailReason !== "undefined" ? ConnectionFailReason : NMConnectionStateReason
    function wifiFailed(net, ssid, open, reason) {
        if (reason === undefined || reason === failReason.None || reason === failReason.Unknown || net.connected) return;
        root.netError = ssid + ": " + failReason.toString(reason).toLowerCase();
        if (reason === failReason.NoSecrets && !open && !root.enterprise(net)) root.pskFor = net.name;
    }
    // Profiles saved under Plasma keep their password in KWallet (psk-flags 1, "agent-owned").
    // Outside Plasma no secret agent hands it over, so NM fails with no-secrets and drops the
    // password typed here again. Setting psk-flags 0 first lets NM store it itself (root-only
    // file in /etc/NetworkManager), which works in every session.
    property var pskNet: null
    property string pskValue: ""
    Process {
        id: pskOwner
        command: ["sh", "-c", "nmcli -g UUID,TYPE connection show | while IFS=: read -r u t; do "
                  + "[ \"$t\" = 802-11-wireless ] && [ \"$(nmcli -g 802-11-wireless.ssid connection show \"$u\")\" = \"$1\" ] "
                  + "&& nmcli connection modify \"$u\" 802-11-wireless-security.psk-flags 0; done; exit 0", "sh", root.pskNet?.name ?? ""]
        onExited: {
            if (root.pskNet) root.pskNet.connectWithPsk(root.pskValue);
            root.pskNet = null;
            root.pskValue = "";
        }
    }
    function joinWithPsk(net, psk) {
        if (typeof net.connectWithPsk !== "function") { root.nmcli(["device", "wifi", "connect", net.name, "password", psk]); return; }
        root.pskNet = net;
        root.pskValue = psk;
        pskOwner.running = true;
    }
    // 802.1X (enterprise) needs a user, a password and often a CA certificate: a psk field can't do it
    function enterprise(net) {
        return [WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.Wpa3SuiteB192,
                WifiSecurityType.DynamicWep, WifiSecurityType.Leap].includes(net.security);
    }
    function netSettings() {
        Ui.controlOpen = false;
        Quickshell.execDetached(["sh", "-c", "command -v nm-connection-editor >/dev/null && exec nm-connection-editor || exec kitty -e nmtui"]);
    }

    property string pskFor: ""            // the wifi network asking for its password
    property string pskText: ""
    property bool pskShown: false
    property string netError: ""
    property string pairingWith: ""       // bt address we paired from here: trust + connect when done
    // destructive row actions (forget, remove) need a second click within 3 s
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function confirm(id) {
        if (root.armed === id) { root.armed = ""; disarm.stop(); return true; }
        root.armed = id;
        disarm.restart();
        return false;
    }

    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDevices: (bt?.devices?.values ?? []).slice()
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || (a.name ?? "").localeCompare(b.name ?? ""))

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    function bars(v, n) { const k = Math.round(Math.max(0, Math.min(1, v)) * n); return "█".repeat(k) + "░".repeat(n - k) }
    function signal(s) { const k = Math.round(s * 4); return "▂▄▆█".slice(0, k).padEnd(4, " ") }

    // ── keyboard focus ──
    property string navKey: ""            // what has the focus, survives a rebuilt row
    function focused(it) {
        root.navKey = it.navKey;
        root.reveal(it);
    }
    function grab(it) {
        if (typeof it.focusIn === "function") it.focusIn();
        else it.forceActiveFocus();
    }
    function restore(it) {
        if (!Ui.controlOpen || it.navKey === "" || it.navKey !== root.navKey) return;
        Qt.callLater(() => { if (it && it.visible) root.grab(it) });
    }
    // the next / previous focusable part of the open tab (the focus chain wraps)
    function nav(forward) {
        const from = root.focusAt(card) ?? card;
        const n = from.nextItemInFocusChain(forward);
        if (n && n !== card) n.forceActiveFocus();
    }
    function focusAt(it) {
        if (it.activeFocus && it.activeFocusOnTab) return it;
        for (const c of it.children) { const f = root.focusAt(c); if (f) return f; }
        return null;
    }
    function focusFirst() {
        root.navKey = "";
        card.forceActiveFocus();
        root.nav(true);
        flick.contentY = 0;
    }
    function reveal(it) {
        const y = it.mapToItem(body, 0, 0).y;
        if (y - 8 < flick.contentY) flick.contentY = Math.max(0, y - 8);
        else if (y + it.height + 8 > flick.contentY + flick.height)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), y + it.height + 8 - flick.height);
    }
    function nextTab(step) {
        const i = root.tabs.findIndex(t => t.id === Ui.controlTab);
        Ui.controlTab = root.tabs[(i + step + root.tabs.length) % root.tabs.length].id;
    }
    Connections {
        target: Ui
        function onControlTabChanged() { if (Ui.controlOpen) Qt.callLater(root.focusFirst) }
    }

    // ── small parts in the design system's look (Ramen Sign) ──
    // text: Geist, scaled with the panel
    component Mono: Text {
        color: Theme.ink
        font.family: Theme.font
        font.pixelSize: Math.round(Theme.body * root.k)
        font.features: { "tnum": 1 }
        elide: Text.ElideRight
    }
    // AREA // WHAT section label: uppercase, tracked, faint
    component Label: Mono {
        color: Theme.faint
        font.pixelSize: Math.round(Theme.label * root.k)
        font.weight: Font.DemiBold
        font.letterSpacing: Theme.tracking * root.k
        font.capitalization: Font.AllUppercase
        Layout.topMargin: 8
        Layout.bottomMargin: 2
    }
    // a neon halo in a part's own colour
    component Glow: MultiEffect {
        shadowEnabled: true
        shadowBlur: 0.7
        shadowOpacity: 0.7
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 0
    }
    // a text button. hue = Theme.ink: the default button (bg-200, hairline, ink text). Any other hue:
    // outlined in that hue (orange = caution, red = destructive, green = go). on: filled solid in its
    // hue with a glow (an armed "sure?", a running scan, a playing track). ⏎ / space press it.
    component Btn: Rectangle {
        id: btn
        property string text
        property color hue: Theme.ink
        property bool on: false
        property bool nav: true               // false: reached another way (row actions)
        property string navKey: nav ? "btn:" + text : ""
        readonly property bool plain: Qt.colorEqual(hue, Theme.ink)
        readonly property color fillHue: plain ? Theme.success : hue
        signal clicked()
        activeFocusOnTab: nav
        onActiveFocusChanged: if (activeFocus) root.focused(btn)
        Component.onCompleted: root.restore(btn)
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { btn.clicked(); e.accepted = true; }
        }
        implicitWidth: bt_.implicitWidth + Math.round(2 * Theme.pad * root.k * 0.75)
        implicitHeight: Math.round(Theme.controlSm * root.k)
        radius: Theme.radius
        color: on ? fillHue
             : plain ? (btnArea.containsMouse ? Theme.bg300 : Theme.bg200)
             : btnArea.containsMouse ? Theme.soft(hue) : Theme.alpha(hue, 0)
        border.width: activeFocus ? Theme.focusRing : 1
        border.color: activeFocus ? Theme.focus : on ? fillHue : plain ? Theme.line : hue
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        layer.enabled: on
        layer.effect: Glow { shadowColor: btn.fillHue; shadowOpacity: 0.55 }
        Mono {
            id: bt_
            anchors.centerIn: parent
            text: btn.text
            color: btn.on ? Theme.inkOnAccent : btn.plain ? Theme.ink : btn.hue
            font.pixelSize: Math.round(Theme.small * root.k)
            font.weight: Font.DemiBold
        }
        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }
    // an on/off switch with its name: a 34 × 18 track, a square knob; green and glowing when on
    component Toggle: Rectangle {
        id: tg
        property string text
        property bool on: false
        property string navKey: "tg:" + text
        signal clicked()
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) root.focused(tg)
        Component.onCompleted: root.restore(tg)
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { tg.clicked(); e.accepted = true; }
        }
        implicitWidth: tgRow.implicitWidth + 12
        implicitHeight: Math.round(Theme.controlSm * root.k)
        radius: Theme.radius
        color: tgArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0)
        border.width: activeFocus ? Theme.focusRing : 0
        border.color: Theme.focus
        RowLayout {
            id: tgRow
            anchors.centerIn: parent
            spacing: Theme.gap
            Mono { text: tg.text; color: tg.on ? Theme.ink : Theme.muted; font.pixelSize: Math.round(Theme.small * root.k) }
            Rectangle {
                id: track
                implicitWidth: Math.round(Theme.switchW * root.k * 0.85)
                implicitHeight: Math.round(18 * root.k * 0.85)
                radius: Theme.radius
                color: tg.on ? Theme.soft(Theme.success) : Theme.bg300
                border.width: 1
                border.color: tg.on ? Theme.success : Theme.line
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                Rectangle {
                    id: knob
                    width: track.height - 6; height: width
                    y: 3
                    x: tg.on ? track.width - width - 3 : 3
                    radius: Theme.radiusSm
                    color: tg.on ? Theme.success : Theme.dim
                    Behavior on x { NumberAnimation { duration: Theme.move; easing.type: Easing.OutCubic } }
                    layer.enabled: tg.on
                    layer.effect: Glow { shadowColor: Theme.success }
                }
            }
        }
        MouseArea { id: tgArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tg.clicked() }
    }
    // a list item: status square · name ······ note · optional action. The current one sits on
    // focus-soft with a cyan square, hover is bg-200, keyboard focus a 2px cyan ring.
    // The action (forget, remove …) is a small outlined button that fills red once armed ("sure?").
    // Keys: ⏎ / space = click, del = the action.
    component Row: Rectangle {
        id: row
        property string name
        property string note
        property color hue: Theme.ink
        property bool current: false
        property string action: ""
        property color actionHue: Theme.danger
        property string navKey: "row:" + name
        signal clicked()
        signal actionClicked()
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) root.focused(row)
        Component.onCompleted: root.restore(row)
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { row.clicked(); e.accepted = true; }
            else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && row.action !== "") { row.actionClicked(); e.accepted = true; }
        }
        Layout.fillWidth: true
        implicitHeight: Math.round(Theme.control * root.k * 0.86)
        radius: Theme.radius
        color: current ? Theme.soft(Theme.focus) : rowArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0)
        border.width: activeFocus ? Theme.focusRing : 0
        border.color: Theme.focus
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: Theme.gap + 2; rightMargin: 4 }
            spacing: Theme.gap
            Rectangle {
                id: mark
                implicitWidth: Theme.status; implicitHeight: Theme.status; radius: 1
                color: row.current ? Theme.focus : row.activeFocus || rowArea.containsMouse ? Theme.muted : Theme.dim
                layer.enabled: row.current
                layer.effect: Glow { shadowColor: Theme.focus }
            }
            Mono { text: row.name; color: row.hue; Layout.fillWidth: true }
            Mono { text: row.note; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
            Btn {
                visible: row.action !== ""
                text: row.action
                hue: row.actionHue
                on: row.action === "sure?"
                nav: false
                implicitHeight: Math.round(16 * root.k)
                onClicked: row.actionClicked()
            }
        }
    }
    // a checkbox row: an LED box (a 14px square; lit with a glowing inner square when on) · name · note
    component Check: Rectangle {
        id: chk
        property string name
        property string note
        property bool on: true
        property color hue: Theme.success
        property string navKey: "chk:" + name
        signal toggled()
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) root.focused(chk)
        Component.onCompleted: root.restore(chk)
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { chk.toggled(); e.accepted = true; }
        }
        Layout.fillWidth: true
        implicitHeight: Math.round(Theme.control * root.k * 0.8)
        radius: Theme.radius
        color: chkArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0)
        border.width: activeFocus ? Theme.focusRing : 0
        border.color: Theme.focus
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            spacing: Theme.gap
            Rectangle {
                implicitWidth: Math.round(14 * root.k * 0.9); implicitHeight: implicitWidth
                radius: Theme.radiusSm
                color: chk.on ? Theme.soft(chk.hue) : Theme.bg200
                border.width: 1
                border.color: chk.on ? chk.hue : Theme.dim
                Rectangle {
                    anchors.centerIn: parent
                    visible: chk.on
                    width: Math.round(parent.width * 0.5); height: width
                    radius: 1
                    color: chk.hue
                    layer.enabled: chk.on
                    layer.effect: Glow { shadowColor: chk.hue }
                }
            }
            Mono { text: chk.name; color: chk.on ? Theme.ink : Theme.muted }
            Mono { text: chk.note; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.fillWidth: true; horizontalAlignment: Text.AlignRight }
        }
        MouseArea { id: chkArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chk.toggled() }
    }
    // a one-line text field: bg-200, hairline, a 2px cyan border and halo while typing;
    // ⏎ accepts, esc cancels (closes when empty), ↑↓ leave it
    component Field: Rectangle {
        id: field
        property alias text: input.text
        property string placeholder
        property bool secret: false
        property color hue: Theme.focus           // kept for callers; focus is always cyan
        property bool error: false
        property string navKey: "field:" + placeholder
        signal accepted()
        signal cancelled()
        function focusIn() { input.forceActiveFocus() }
        Component.onCompleted: root.restore(field)
        Layout.fillWidth: true
        implicitHeight: Math.round(Theme.field * root.k * 0.8)
        radius: Theme.radius
        color: Theme.bg200
        border.width: input.activeFocus || error ? Theme.focusRing : 1
        border.color: error ? Theme.danger : input.activeFocus ? Theme.focus : Theme.line
        Behavior on border.color { ColorAnimation { duration: Theme.fast } }
        layer.enabled: input.activeFocus
        layer.effect: Glow { shadowColor: Theme.focus; shadowOpacity: 0.45; shadowBlur: 0.5 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
        TextInput {
            id: input
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.ink
            selectionColor: Theme.focus
            selectedTextColor: Theme.inkOnAccent
            cursorDelegate: Rectangle {
                width: 2; color: Theme.focus
                visible: input.activeFocus
                SequentialAnimation on opacity {
                    running: input.activeFocus; loops: Animation.Infinite
                    NumberAnimation { to: 1; duration: 0 } PauseAnimation { duration: 525 }
                    NumberAnimation { to: 0; duration: 0 } PauseAnimation { duration: 525 }
                }
            }
            font.family: Theme.font
            font.pixelSize: Math.round(Theme.body * root.k)
            echoMode: field.secret ? TextInput.Password : TextInput.Normal
            passwordCharacter: "•"
            clip: true
            selectByMouse: true
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) root.focused(field)
            onAccepted: field.accepted()
            // esc in an empty field falls through and closes the panel; tab switches tabs
            Keys.onEscapePressed: e => { if (text === "") e.accepted = false; else field.cancelled() }
            Keys.onUpPressed: root.nav(false)
            Keys.onDownPressed: root.nav(true)
        }
        Mono {
            anchors { fill: parent; leftMargin: 10 }
            verticalAlignment: Text.AlignVCenter
            visible: input.text === "" && !input.activeFocus
            text: field.placeholder
            color: Theme.faint
        }
    }
    // a level: name · a thick track (8px) with a two-hue gradient fill and a square thumb, both
    // glowing · the value as a small tinted tag · mute. Click or drag to set, scroll ±5 %;
    // keys ←→ ±5 % (⇧ ±1 %), ⏎ / m mute. Focus: a cyan ring around the whole row, never on the hue.
    component Level: Rectangle {
        id: lvl
        property real value: 0
        readonly property real level: isNaN(value) ? 0 : Math.max(0, Math.min(1, value))   // NaN until PipeWire has sent it
        property bool muted: false
        property color hue: Theme.rose            // the first hue of the pair
        property color hue2: Theme.red            // the second: neighbours, so the fill reads as one tube
        readonly property color a: muted ? Theme.dim : hue
        readonly property color b: muted ? Theme.dim : hue2
        property string name: "vol"
        property string navKey: "lvl:" + name
        signal picked(real v)
        signal toggleMute()
        activeFocusOnTab: true
        onActiveFocusChanged: if (activeFocus) root.focused(lvl)
        Component.onCompleted: root.restore(lvl)
        Keys.onPressed: e => {
            const step = (e.modifiers & Qt.ShiftModifier) ? 0.01 : 0.05;
            if (e.key === Qt.Key_Left || e.key === Qt.Key_H) lvl.picked(Math.max(0, lvl.level - step));
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_L) lvl.picked(Math.min(1, lvl.level + step));
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space || e.key === Qt.Key_M) lvl.toggleMute();
            else return;
            e.accepted = true;
        }
        Layout.fillWidth: true
        implicitHeight: Math.round(32 * root.k * 0.9)
        implicitWidth: lvlRow.implicitWidth + 12
        radius: Theme.radius
        color: "transparent"
        border.width: activeFocus ? Theme.focusRing : 0
        border.color: Theme.focus
      RowLayout {
        id: lvlRow
        anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
        spacing: Theme.pad
        Mono { text: lvl.name; color: lvl.activeFocus ? Theme.ink : Theme.muted; Layout.preferredWidth: Math.round(40 * root.k) }
        Item {
            id: trackBox
            Layout.fillWidth: true
            implicitHeight: Math.round(Theme.thumb * root.k * 0.9)
            Rectangle {
                id: lvlTrack
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: Math.round(Theme.track * root.k * 0.9)
                radius: Theme.radiusSm
                color: Theme.bg300
                Rectangle {
                    id: lvlFill
                    height: parent.height
                    width: parent.width * lvl.level
                    radius: Theme.radiusSm
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: lvl.a }
                        GradientStop { position: 1; color: lvl.b }
                    }
                    layer.enabled: !lvl.muted && lvl.level > 0
                    layer.effect: Glow { shadowColor: lvl.b; shadowOpacity: 0.55 }
                }
            }
            Rectangle {
                id: lvlThumb
                width: trackBox.height; height: width
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(trackBox.width - width, trackBox.width * lvl.level - width / 2))
                radius: Theme.radius
                color: Theme.ink
                border.width: 3
                border.color: lvl.b
                layer.enabled: !lvl.muted
                layer.effect: Glow { shadowColor: lvl.b; shadowOpacity: 0.7 }
            }
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -4; anchors.bottomMargin: -4
                cursorShape: Qt.PointingHandCursor
                function at(x) { lvl.picked(Math.max(0, Math.min(1, x / trackBox.width))) }
                onPressed: m => at(m.x)
                onPositionChanged: m => { if (pressed) at(m.x) }
                onWheel: w => lvl.picked(Math.max(0, Math.min(1, lvl.level + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
        }
        Rectangle {
            Layout.preferredWidth: Math.round(46 * root.k)
            implicitHeight: valTxt.implicitHeight + 2
            radius: Theme.radiusSm
            color: lvl.muted ? Theme.bg200 : Theme.alpha(lvl.b, 0.12)
            Mono {
                id: valTxt
                anchors.centerIn: parent
                text: lvl.muted ? "off" : Math.round(lvl.level * 100) + "%"
                color: lvl.muted ? Theme.faint : lvl.b
                font.pixelSize: Math.round(Theme.small * root.k)
                font.weight: Font.DemiBold
            }
        }
        Btn { text: lvl.muted ? "unmute" : "mute"; hue: Theme.warning; on: lvl.muted; nav: false; onClicked: lvl.toggleMute() }
      }
    }
    // a line tab: a square mark in the tab's hue · the name · its number key. Current: ink, the mark
    // lit, a 2px underline in the hue with a neon glow and a soft wash of the hue rising from it.
    component Tab: Rectangle {
        id: tab
        property string text
        property string num
        property color hue: Theme.focus
        property bool current: false
        signal clicked()
        implicitWidth: tabRow.implicitWidth + 2 * Theme.pad
        implicitHeight: Math.round(36 * root.k * 0.85)
        topLeftRadius: Theme.radius; topRightRadius: Theme.radius
        gradient: Gradient {
            GradientStop { position: 0.15; color: tab.current ? Theme.alpha(tab.hue, 0) : tabArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
            GradientStop { position: 1; color: tab.current ? Theme.soft(tab.hue) : tabArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
        }
        RowLayout {
            id: tabRow
            anchors.centerIn: parent
            spacing: Theme.gap
            Rectangle {
                implicitWidth: Theme.status; implicitHeight: Theme.status; radius: 1
                color: tab.current || tabArea.containsMouse ? tab.hue : Theme.dim
                layer.enabled: tab.current
                layer.effect: Glow { shadowColor: tab.hue }
            }
            Mono { text: tab.text; color: tab.current || tabArea.containsMouse ? Theme.ink : Theme.faint; font.weight: Font.DemiBold }
            Rectangle {
                implicitWidth: Math.max(implicitHeight, numTxt.implicitWidth + 8); implicitHeight: Math.round(16 * root.k * 0.85)
                radius: Theme.radiusSm
                color: tab.current ? tab.hue : Theme.bg300
                Mono { id: numTxt; anchors.centerIn: parent; text: tab.num; color: tab.current ? Theme.inkOnAccent : Theme.muted; font.pixelSize: Math.round(Theme.label * root.k); font.weight: Font.DemiBold }
            }
        }
        Rectangle {
            visible: tab.current
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.focusRing
            color: tab.hue
            layer.enabled: tab.current
            layer.effect: Glow { shadowColor: tab.hue; shadowOpacity: 0.9 }
        }
        MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tab.clicked() }
    }

    HyprlandFocusGrab {
        windows: [panel]
        active: Ui.controlOpen && panel.visible
        onCleared: Ui.controlOpen = false
    }

    PanelWindow {
        id: panel
        visible: Ui.controlOpen || root.shown > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nook-control"
        WlrLayershell.keyboardFocus: Ui.controlOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { bottom: true; right: true }
        // bottom right, lined up with the bar: the card's right edge on the clock pill's, and Theme.edge
        // above the bar like the gap between windows. Halo room above and to the left.
        readonly property int halo: 56
        readonly property int below: Theme.bar - (Theme.bar - Theme.pill) / 2 + Theme.edge   // Theme.edge above the pills
        mask: Region { item: card }
        implicitWidth: halo + card.width + Theme.edge
        implicitHeight: halo + Math.min(card.implicitHeight, (screen?.height ?? 1440) - 120) + below
        color: "transparent"
        onVisibleChanged: if (visible) focusTimer.restart()
        // the layer surface takes keyboard focus a moment after it maps
        Timer { id: focusTimer; interval: 50; onTriggered: root.focusFirst() }

        // the cyan halo around the card: short and soft, and the window leaves it room (halo) so
        // it fades out instead of being cut off at the window's edge. Only the card takes clicks.
        RectangularShadow {
            anchors.fill: card
            opacity: root.shown
            transform: Translate { y: (1 - root.shown) * 10 }
            radius: Theme.radiusLg
            blur: 8
            spread: 0
            color: Theme.alpha(Theme.focus, 0.3)
        }

        Rectangle {
            id: card
            opacity: root.shown
            transform: Translate { y: (1 - root.shown) * 10 }
            x: panel.halo; y: panel.halo
            width: Math.round(560 * root.k)
            height: parent.height - panel.halo - panel.below
            implicitHeight: body.implicitHeight + 2
            radius: Theme.radiusLg
            color: Theme.bg100
            border.width: 1
            border.color: Theme.focus
            clip: true
            focus: true
            // whatever the focused part didn't take ends up here
            Keys.onPressed: e => {
                const k = e.key;
                if (k === Qt.Key_Escape) Ui.controlOpen = false;
                else if (k === Qt.Key_Tab) root.nextTab(1);
                else if (k === Qt.Key_Backtab) root.nextTab(-1);
                else if (k === Qt.Key_Down || k === Qt.Key_J) root.nav(true);
                else if (k === Qt.Key_Up || k === Qt.Key_K) root.nav(false);
                else if (k >= Qt.Key_1 && k < Qt.Key_1 + root.tabs.length) Ui.controlTab = root.tabs[k - Qt.Key_1].id;
                else return;
                e.accepted = true;
            }

            Flickable {
                id: flick
                anchors.fill: parent
                contentHeight: body.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                ColumnLayout {
                    id: body
                    width: card.width
                    spacing: 0

                    // ── header: title, then the line tabs on a hairline ──
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: 14
                        Layout.bottomMargin: 6
                        spacing: 6
                        Text { text: "λ"; color: Theme.accent; font.family: Theme.font; font.pixelSize: Math.round(Theme.title * root.k); font.weight: Font.DemiBold }
                        Text { text: "Control"; color: Theme.ink; font.family: Theme.font; font.pixelSize: Math.round(Theme.title * root.k); font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: tabStrip.implicitHeight
                        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.line }
                        RowLayout {
                            id: tabStrip
                            anchors { left: parent.left; leftMargin: 10 }
                            spacing: 2
                            Repeater {
                                model: root.tabs
                                Tab {
                                    required property var modelData
                                    required property int index
                                    text: modelData.id
                                    num: index + 1
                                    hue: modelData.hue
                                    current: Ui.controlTab === modelData.id
                                    onClicked: Ui.controlTab = modelData.id
                                }
                            }
                        }
                    }

                    // ── CAL: the month (today in gold, days with events marked), and below it the
                    //    events of the picked day, or the next ones (CalDAV, Feeds.cal: 7 days ahead) ──
                    ColumnLayout {
                        id: calTab
                        visible: Ui.controlTab === "cal"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        SystemClock { id: calClock; precision: SystemClock.Minutes }
                        readonly property date today: calClock.date
                        property int year: today.getFullYear()
                        property int month: today.getMonth()          // 0–11
                        property int picked: 0                        // a day key, 0 = none
                        function key(d) { return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate() }
                        function shift(n) {
                            const d = new Date(year, month + n, 1);
                            year = d.getFullYear(); month = d.getMonth(); picked = 0;
                        }
                        function home() { year = today.getFullYear(); month = today.getMonth(); picked = 0 }
                        onVisibleChanged: if (visible) { home(); if (Feeds.cal.ok !== true) Feeds.refreshCal() }

                        readonly property var events: Feeds.cal.ok === true ? Feeds.cal.events : []
                        // day key → number of events
                        readonly property var marked: {
                            const m = {};
                            for (const e of events) { const k = key(new Date(e.start * 1000)); m[k] = (m[k] ?? 0) + 1; }
                            return m;
                        }
                        // the 6 × 7 days shown, weeks starting on Monday
                        readonly property var cells: {
                            const first = new Date(year, month, 1);
                            const lead = (first.getDay() + 6) % 7;
                            const out = [];
                            for (let i = 0; i < 42; i++) out.push(new Date(year, month, 1 - lead + i));
                            return out;
                        }
                        readonly property var shown: picked
                            ? events.filter(e => key(new Date(e.start * 1000)) === picked)
                            : events.slice(0, 6)

                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: "CAL // " + Qt.locale().standaloneMonthName(calTab.month).toLowerCase() + " " + calTab.year }
                            Item { Layout.fillWidth: true }
                            Btn { text: "‹"; hue: Theme.gold; onClicked: calTab.shift(-1) }
                            Btn { text: "today"; hue: Theme.gold; on: calTab.year === calTab.today.getFullYear() && calTab.month === calTab.today.getMonth() && !calTab.picked; onClicked: calTab.home() }
                            Btn { text: "›"; hue: Theme.gold; onClicked: calTab.shift(1) }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            columns: 7
                            columnSpacing: 4
                            rowSpacing: 2
                            Repeater {
                                model: 7
                                Mono {
                                    required property int index
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Qt.locale().dayName((index + 1) % 7, Locale.ShortFormat).replace(".", "").toLowerCase()
                                    color: index >= 5 ? Theme.muted : Theme.faint
                                    font.pixelSize: Math.round(Theme.label * root.k)
                                    font.bold: true
                                }
                            }
                            Repeater {
                                model: calTab.cells
                                Rectangle {
                                    id: cell
                                    required property var modelData
                                    required property int index
                                    readonly property int k: calTab.key(modelData)
                                    readonly property bool inMonth: modelData.getMonth() === calTab.month
                                    readonly property bool isToday: k === calTab.key(calTab.today)
                                    readonly property bool isPicked: k === calTab.picked
                                    readonly property int count: calTab.marked[k] ?? 0
                                    Layout.fillWidth: true
                                    implicitHeight: Math.round(26 * root.k)
                                    radius: Theme.radiusSm
                                    color: isToday ? Theme.gold : isPicked ? Theme.soft(Theme.cyan) : cellArea.containsMouse ? Theme.bg300 : "transparent"
                                    border.width: isPicked ? 1 : 0
                                    border.color: Theme.cyan
                                    Mono {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: cell.count ? -3 : 0
                                        text: cell.modelData.getDate()
                                        color: cell.isToday ? Theme.inkOnAccent : !cell.inMonth ? Theme.faint
                                             : cell.index % 7 >= 5 ? Theme.muted : Theme.ink
                                        font.bold: cell.isToday
                                    }
                                    // one square per event, at most three
                                    RowLayout {
                                        visible: cell.count > 0
                                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                                        spacing: 2
                                        Repeater {
                                            model: Math.min(3, cell.count)
                                            Rectangle { width: 4; height: 4; radius: 1; color: cell.isToday ? Theme.inkOnAccent : Theme.aqua }
                                        }
                                    }
                                    MouseArea {
                                        id: cellArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calTab.picked = cell.isPicked ? 0 : cell.k
                                    }
                                }
                            }
                        }

                        Label {
                            Layout.topMargin: 8
                            text: calTab.picked
                                ? "DAY // " + Qt.locale().toString(new Date(Math.floor(calTab.picked / 10000), Math.floor(calTab.picked / 100) % 100 - 1, calTab.picked % 100), "ddd dd.MM.").toLowerCase()
                                : "NEXT // " + calTab.events.length + " in 7 days"
                        }
                        Repeater {
                            model: calTab.shown
                            Row {
                                required property var modelData
                                readonly property date at: new Date(modelData.start * 1000)
                                navKey: "cal:" + modelData.start + modelData.title
                                name: (calTab.picked ? "" : Qt.locale().toString(at, "ddd").replace(".", "").toLowerCase() + " ")
                                      + (modelData.allday ? "  ···" : Qt.formatTime(at, "HH:mm")) + "  " + modelData.title
                                note: modelData.where || modelData.cal
                                hue: Theme.ink
                                onClicked: calTab.picked = calTab.key(at)
                            }
                        }
                        Mono {
                            visible: calTab.shown.length === 0
                            text: Feeds.cal.ok !== true ? "  no calendar · set it up in the nook tab (CalDAV)"
                                : calTab.picked ? "  nothing that day (only the next 7 days are loaded)" : "  nothing in the next 7 days"
                            color: Theme.faint
                            font.pixelSize: Math.round(Theme.small * root.k)
                        }
                    }

                    // ── AUDIO ──
                    ColumnLayout {
                        visible: Ui.controlTab === "audio"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        Label { text: "AUDIO // OUT" }
                        Level {
                            name: "vol"
                            hue: Theme.rose
                            value: Pipewire.defaultAudioSink?.audio?.volume ?? 0
                            muted: Pipewire.defaultAudioSink?.audio?.muted ?? false
                            onPicked: v => { if (Pipewire.defaultAudioSink?.audio) Pipewire.defaultAudioSink.audio.volume = v }
                            onToggleMute: { const a = Pipewire.defaultAudioSink?.audio; if (a) a.muted = !a.muted }
                        }
                        Repeater {
                            model: root.sinks
                            Row {
                                required property var modelData
                                navKey: "sink:" + modelData.id
                                name: root.label(modelData)
                                note: modelData === Pipewire.defaultAudioSink ? "default" : ""
                                current: modelData === Pipewire.defaultAudioSink
                                hue: current ? Theme.ink : Theme.muted
                                onClicked: Pipewire.preferredDefaultAudioSink = modelData
                            }
                        }

                        Label { text: "AUDIO // IN" }
                        Level {
                            name: "mic"
                            hue: Theme.aqua
                            hue2: Theme.cyan
                            value: Pipewire.defaultAudioSource?.audio?.volume ?? 0
                            muted: Pipewire.defaultAudioSource?.audio?.muted ?? false
                            onPicked: v => { if (Pipewire.defaultAudioSource?.audio) Pipewire.defaultAudioSource.audio.volume = v }
                            onToggleMute: { const a = Pipewire.defaultAudioSource?.audio; if (a) a.muted = !a.muted }
                        }
                        Repeater {
                            model: root.sources
                            Row {
                                required property var modelData
                                navKey: "source:" + modelData.id
                                name: root.label(modelData)
                                note: modelData === Pipewire.defaultAudioSource ? "default" : ""
                                current: modelData === Pipewire.defaultAudioSource
                                hue: current ? Theme.ink : Theme.muted
                                onClicked: Pipewire.preferredDefaultAudioSource = modelData
                            }
                        }

                        Label { text: "MIXER // APPS"; visible: root.streams.length > 0 }
                        Repeater {
                            model: root.streams
                            Level {
                                required property var modelData
                                navKey: "stream:" + modelData.id
                                name: root.appName(modelData).slice(0, 4)
                                hue: Theme.rose
                                value: modelData.audio?.volume ?? 0
                                muted: modelData.audio?.muted ?? false
                                onPicked: v => { if (modelData.audio) modelData.audio.volume = v }
                                onToggleMute: { if (modelData.audio) modelData.audio.muted = !modelData.audio.muted }
                            }
                        }
                        Mono { visible: root.streams.length === 0; text: "  nothing is playing sound"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.topMargin: 6 }
                    }

                    // ── NET ──
                    ColumnLayout {
                        visible: Ui.controlTab === "net"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        Label { text: "NET // WIRED"; visible: root.wired.length > 0 }
                        Repeater {
                            model: root.wired
                            Row {
                                required property var modelData
                                readonly property bool up: modelData.state === "connected"
                                navKey: "wired:" + modelData.dev
                                name: modelData.dev + (modelData.profile ? "  " + modelData.profile : "")
                                readonly property bool cable: modelData.state !== "unavailable"
                                note: cable ? modelData.state : "no cable"
                                current: up
                                hue: up ? Theme.ink : Theme.muted
                                action: !cable ? "" : up ? "disconnect" : "connect"
                                actionHue: up ? Theme.warning : Theme.ink
                                onClicked: if (cable) actionClicked()
                                onActionClicked: root.nmcli(["device", up ? "disconnect" : "connect", modelData.dev])
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.profiles.length > 0
                            Label { text: "NET // PROFILES · " + root.profiles.length }
                            Item { Layout.fillWidth: true }
                            Btn {
                                visible: root.cabled.length > 0
                                navKey: "btn:wired-target"
                                text: "on " + root.target + (root.cabled.length > 1 ? "  ⇄" : "")
                                onClicked: root.cycleTarget()
                            }
                        }
                        Repeater {
                            model: root.profiles
                            Row {
                                required property var modelData
                                readonly property bool missing: modelData.bound === "missing"
                                navKey: "profile:" + modelData.uuid
                                name: modelData.name
                                note: root.profileNote(modelData)
                                current: modelData.active !== ""
                                hue: current || !missing ? Theme.ink : Theme.faint
                                onClicked: {
                                    if (missing && !current) root.netError = modelData.name + ": its adapter isn't plugged in";
                                    else if (root.wiredBusy === "") root.wiredProfile(modelData);
                                }
                            }
                        }

                        Label { text: "NET // VPN · " + root.vpns.length; visible: root.vpns.length > 0 }
                        Repeater {
                            model: root.vpns
                            Row {
                                required property var modelData
                                readonly property bool up: modelData.state === "activated"
                                navKey: "vpn:" + modelData.uuid
                                name: modelData.name
                                note: root.vpnNote(modelData)
                                current: up
                                hue: up ? Theme.ink : modelData.state !== "" ? Theme.amber : Theme.blue
                                action: modelData.state === "" ? "connect" : "disconnect"
                                actionHue: modelData.state === "" ? Theme.blue : Theme.orange
                                onClicked: actionClicked()
                                onActionClicked: root.vpnToggle(modelData)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: "NET // WIFI" + (root.wifiDev ? "  " + root.wifiDev.name : "") }
                            Mono {
                                visible: root.wifiDev?.scannerEnabled ?? false
                                text: "scanning…"; color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k)
                                Layout.topMargin: 6; Layout.bottomMargin: 2
                            }
                            Item { Layout.fillWidth: true }
                            Toggle {
                                text: "wifi"
                                on: Networking.wifiEnabled
                                onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                            }
                            Btn { text: "Settings"; onClicked: root.netSettings() }
                        }
                        Mono { visible: !root.wifiDev; text: "  no wifi device"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
                        Repeater {
                            model: Networking.wifiEnabled ? root.wifiNets.slice(0, 12) : []
                            ColumnLayout {
                                id: wrow
                                required property var modelData
                                readonly property string ssid: modelData.name || "(hidden)"
                                readonly property bool open: modelData.security === WifiSecurityType.Open
                                readonly property bool busy: modelData.stateChanging || modelData.state === root.netState.Connecting
                                readonly property bool asking: root.pskFor !== "" && root.pskFor === modelData.name
                                Layout.fillWidth: true
                                spacing: 3

                                Connections {
                                    target: wrow.modelData
                                    ignoreUnknownSignals: true
                                    function onConnectionFailed(reason) { root.wifiFailed(wrow.modelData, wrow.ssid, wrow.open, reason) }
                                    function onNmReasonChanged() { root.wifiFailed(wrow.modelData, wrow.ssid, wrow.open, wrow.modelData.nmReason) }
                                    function onConnectedChanged() {
                                        if (wrow.modelData.connected && root.pskFor === wrow.modelData.name) root.pskFor = "";
                                        if (wrow.modelData.connected) root.netError = "";
                                    }
                                }

                                Row {
                                    navKey: "wifi:" + wrow.ssid
                                    name: wrow.ssid
                                    note: (wrow.busy ? "connecting…  " : wrow.modelData.connected ? "connected  " : wrow.modelData.known ? "known  " : "")
                                          + (wrow.open ? "open " : "") + root.signal(wrow.modelData.signalStrength)
                                    current: wrow.modelData.connected || wrow.asking
                                    hue: wrow.modelData.connected || wrow.modelData.known ? Theme.ink : Theme.muted
                                    action: wrow.modelData.known ? (root.armed === "wifi:" + wrow.ssid ? "sure?" : "forget") : ""
                                    // known and open networks connect right away; new secured ones ask below
                                    onClicked: {
                                        root.netError = "";
                                        if (wrow.modelData.connected) wrow.modelData.disconnect();
                                        else if (wrow.modelData.known || wrow.open) wrow.modelData.connect();
                                        else if (root.enterprise(wrow.modelData)) root.netSettings();
                                        else { root.pskText = ""; root.pskFor = wrow.asking ? "" : wrow.modelData.name; }
                                    }
                                    onActionClicked: { if (root.confirm("wifi:" + wrow.ssid)) wrow.modelData.forget() }
                                }
                                RowLayout {
                                    visible: wrow.asking
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 30
                                    Layout.bottomMargin: 4
                                    spacing: 6
                                    onVisibleChanged: if (visible) psk.focusIn()
                                    Mono { text: "password"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
                                    // the row is rebuilt as signals change; the typed text is kept in root
                                    Field {
                                        id: psk
                                        navKey: "psk:" + wrow.ssid
                                        text: root.pskText
                                        onTextChanged: root.pskText = text
                                        secret: !showPsk.on
                                        placeholder: "password"
                                        onAccepted: if (text.length >= 8) { root.joinWithPsk(wrow.modelData, text); root.netError = "" }
                                                    else root.netError = "a wifi password has at least 8 characters"
                                        onCancelled: root.pskFor = ""
                                    }
                                    Btn { id: showPsk; text: root.pskShown ? "Hide" : "Show"; on: root.pskShown; hue: Theme.ink; onClicked: root.pskShown = !root.pskShown }
                                    Btn { text: "Join"; hue: Theme.success; on: psk.text.length >= 8; onClicked: psk.accepted() }
                                }
                            }
                        }
                        Mono {
                            visible: root.netError !== ""
                            Layout.fillWidth: true
                            text: root.netError
                            color: Theme.danger; font.pixelSize: Math.round(Theme.small * root.k); wrapMode: Text.Wrap
                        }
                        Mono {
                            text: "⏎ / click: connect · profiles go to their own adapter, else to the one shown on the right · del: forget"
                            color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k); Layout.topMargin: 6; Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                    }

                    // ── BT ──
                    ColumnLayout {
                        visible: Ui.controlTab === "bt"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: "BT // " + (root.bt?.name ?? "no adapter") }
                            Item { Layout.fillWidth: true }
                            Toggle {
                                visible: !!root.bt
                                text: "bluetooth"
                                on: root.bt?.enabled ?? false
                                onClicked: root.bt.enabled = !root.bt.enabled
                            }
                            Btn {
                                visible: root.bt?.enabled ?? false
                                text: root.bt?.discovering ? "Scanning…" : "Scan"
                                on: root.bt?.discovering ?? false
                                onClicked: root.bt.discovering = !root.bt.discovering
                            }
                        }
                        Repeater {
                            model: (root.bt?.enabled ?? false) ? root.btDevices.slice(0, 14) : []
                            Row {
                                id: brow
                                required property var modelData
                                readonly property bool connecting: modelData.state === BluetoothDeviceState.Connecting
                                navKey: "bt:" + modelData.address
                                Connections {
                                    target: brow.modelData
                                    // paired from here: trust it (reconnects by itself later) and connect
                                    function onPairedChanged() {
                                        if (brow.modelData.paired && root.pairingWith === brow.modelData.address) {
                                            root.pairingWith = "";
                                            brow.modelData.trusted = true;
                                            brow.modelData.connect();
                                        }
                                    }
                                }
                                name: modelData.name || modelData.address
                                note: (modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%  " : "")
                                      + (modelData.connected ? "connected" : modelData.pairing ? "pairing…"
                                         : connecting ? "connecting…"
                                         : modelData.paired ? "paired" : "new")
                                current: modelData.connected
                                hue: modelData.connected || modelData.paired ? Theme.ink : Theme.muted
                                action: modelData.pairing ? "cancel"
                                      : modelData.paired ? (root.armed === "bt:" + modelData.address ? "sure?" : "forget") : ""
                                onClicked: {
                                    if (modelData.connected) modelData.disconnect();
                                    else if (modelData.paired) modelData.connect();
                                    else if (!modelData.pairing) { root.pairingWith = modelData.address; modelData.pair(); }
                                }
                                onActionClicked: {
                                    if (modelData.pairing) modelData.cancelPair();
                                    else if (root.confirm("bt:" + modelData.address)) modelData.forget();
                                }
                            }
                        }
                        Mono {
                            visible: (root.bt?.enabled ?? false) && root.btDevices.length === 0
                            text: "  no devices · press scan"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k)
                        }
                        Mono {
                            text: "⏎ / click: connect / disconnect · del: forget · new devices pair and connect (scan first)"
                            color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k); Layout.topMargin: 6; Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                    }

                    // ── WX: the weather from bin/nook-feed (wttr.in), in the design system's two-tone weather icons:
                    //    now (icon, temperature, sky, feels, min / max), the readings, the next hours, three days,
                    //    and the place. Polls while this tab is open, even with the bar item off. ──
                    ColumnLayout {
                        id: wxTab
                        visible: Ui.controlTab === "wx"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3
                        readonly property var w: Feeds.weather
                        readonly property bool ok: w.ok === true
                        function day(date, i) {
                            if (i === 0) return "today";
                            if (i === 1) return "tomorrow";
                            return date ? Qt.formatDate(new Date(date + "T12:00:00"), "dddd").toLowerCase() : "";
                        }
                        component WxIcon: Image {
                            property string name
                            property real size: Theme.icon * root.k
                            source: Icons.weather(name)
                            sourceSize: Qt.size(Math.round(size * 2), Math.round(size * 2))
                            Layout.preferredWidth: size; Layout.preferredHeight: size
                            Layout.alignment: Qt.AlignVCenter
                        }
                        // a reading: icon, name in faint, value in ink
                        component Reading: RowLayout {
                            property string icon
                            property string name
                            property string value
                            property color hue: Theme.ink
                            property real turn: 0
                            Layout.fillWidth: true
                            spacing: Theme.gap
                            WxIcon { name: parent.icon; rotation: parent.turn }
                            Mono { text: parent.name; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.fillWidth: true }
                            Mono { text: parent.value; color: parent.hue; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignRight }
                        }

                        Mono {
                            visible: !wxTab.ok
                            Layout.fillWidth: true
                            text: wxTab.w.error ? "No weather: " + wxTab.w.error + ". Check the place below or the network." : "Loading the weather …"
                            color: wxTab.w.error ? Theme.danger : Theme.faint
                            wrapMode: Text.Wrap
                        }

                        // now
                        RowLayout {
                            visible: wxTab.ok
                            Layout.fillWidth: true
                            spacing: Theme.pad
                            WxIcon { name: wxTab.w.icon ?? "cloudy"; size: 52 * root.k }
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                RowLayout {
                                    spacing: Theme.gap
                                    Text {
                                        text: (wxTab.w.temp ?? "") + "°"
                                        color: Theme.ink
                                        font { family: Theme.font; pixelSize: Math.round(Theme.hero * root.k); weight: Font.DemiBold; features: { "tnum": 1 } }
                                    }
                                    Mono { text: wxTab.w.desc ?? ""; color: Theme.muted; Layout.alignment: Qt.AlignBaseline; Layout.fillWidth: true }
                                }
                                Mono {
                                    text: "feels " + (wxTab.w.feels ?? "") + "° · low " + (wxTab.w.min ?? "") + "° · high " + (wxTab.w.max ?? "") + "°"
                                    color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k)
                                }
                            }
                            Mono { text: wxTab.w.place ?? ""; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.alignment: Qt.AlignTop }
                        }

                        Label { visible: wxTab.ok; text: "WX // NOW" }
                        GridLayout {
                            visible: wxTab.ok
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 2 * Theme.pad
                            rowSpacing: 4
                            Reading { icon: "humidity"; name: "humidity"; value: (wxTab.w.hum ?? "") + " %" }
                            Reading {
                                icon: "wind-direction"; name: "wind " + (wxTab.w.dirName ?? "").toLowerCase()
                                value: (wxTab.w.wind ?? "") + " km/h"
                                // the icon points north-east; wttr.in gives where the wind comes from, so it blows the other way
                                turn: ((wxTab.w.dir ?? 0) + 180 - 45) % 360
                            }
                            Reading {
                                icon: "rain-chance"; name: "rain, next hours"; value: (wxTab.w.rain ?? 0) + " %"
                                hue: (wxTab.w.rain ?? 0) >= 50 ? Theme.blue : Theme.ink
                            }
                            Reading {
                                icon: "uv-index"; name: "uv index"; value: String(wxTab.w.uv ?? "")
                                hue: (wxTab.w.uv ?? 0) >= 6 ? Theme.heat(Math.min(1, (wxTab.w.uv ?? 0) / 10)) : Theme.ink
                            }
                            Reading { icon: "sunrise"; name: "sunrise"; value: wxTab.w.sunrise ?? ""; visible: (wxTab.w.sunrise ?? "") !== "" }
                            Reading { icon: "sunset"; name: "sunset"; value: wxTab.w.sunset ?? ""; visible: (wxTab.w.sunset ?? "") !== "" }
                            Reading { icon: "pressure"; name: "pressure"; value: (wxTab.w.pressure ?? "") + " hPa"; visible: (wxTab.w.pressure ?? 0) > 0 }
                        }

                        Label { visible: wxTab.ok && (wxTab.w.next ?? []).length > 0; text: "WX // NEXT HOURS" }
                        RowLayout {
                            visible: wxTab.ok
                            Layout.fillWidth: true
                            spacing: 0
                            Repeater {
                                model: wxTab.w.next ?? []
                                ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    spacing: 3
                                    Mono { Layout.alignment: Qt.AlignHCenter; text: modelData.h + ":00"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
                                    WxIcon { Layout.alignment: Qt.AlignHCenter; name: modelData.icon ?? "cloudy"; size: 22 * root.k }
                                    Mono { Layout.alignment: Qt.AlignHCenter; text: modelData.t + "°"; font.weight: Font.DemiBold }
                                    Mono {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.rain + " %"
                                        color: modelData.rain >= 50 ? Theme.blue : Theme.faint
                                        font.pixelSize: Math.round(Theme.small * root.k)
                                    }
                                }
                            }
                        }

                        Label { visible: wxTab.ok && (wxTab.w.days ?? []).length > 0; text: "WX // DAYS" }
                        Repeater {
                            model: wxTab.ok ? (wxTab.w.days ?? []) : []
                            RowLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: Theme.gap
                                Mono { text: wxTab.day(modelData.date, index); color: index === 0 ? Theme.ink : Theme.muted; Layout.preferredWidth: Math.round(86 * root.k) }
                                WxIcon { name: modelData.icon ?? "cloudy" }
                                Mono { text: modelData.min + "°"; color: Theme.faint; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: Math.round(34 * root.k) }
                                // the day's range on a shared −10 … 35 °C scale, coloured by the high
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 6; radius: 1
                                    color: Theme.bg300
                                    readonly property real lo: Math.max(0, Math.min(1, (modelData.min + 10) / 45))
                                    readonly property real hi: Math.max(0, Math.min(1, (modelData.max + 10) / 45))
                                    Rectangle {
                                        x: parent.width * parent.lo
                                        width: Math.max(6, parent.width * (parent.hi - parent.lo))
                                        height: parent.height; radius: 1
                                        color: modelData.max >= 30 ? Theme.red : modelData.max >= 22 ? Theme.orange : modelData.max >= 12 ? Theme.gold : Theme.aqua
                                    }
                                }
                                Mono { text: modelData.max + "°"; font.weight: Font.DemiBold; Layout.preferredWidth: Math.round(34 * root.k) }
                                Mono {
                                    text: modelData.rain + " %"
                                    color: modelData.rain >= 50 ? Theme.blue : Theme.faint
                                    horizontalAlignment: Text.AlignRight
                                    Layout.preferredWidth: Math.round(44 * root.k)
                                }
                            }
                        }

                        Label { text: "WX // PLACE" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Field {
                                id: place
                                text: Feeds.conf.weather?.location ?? ""
                                placeholder: "city, ~landmark or airport · empty = by IP"
                                onAccepted: Feeds.setConf("weather", "location", text.trim())
                                onCancelled: text = Feeds.conf.weather?.location ?? ""
                            }
                            Btn { text: "Set"; onClicked: place.accepted() }
                        }
                        Mono {
                            visible: Feeds.confError !== ""
                            Layout.fillWidth: true
                            text: Feeds.confError
                            color: Theme.danger; font.pixelSize: Math.round(Theme.small * root.k); wrapMode: Text.Wrap
                        }
                        Mono {
                            Layout.fillWidth: true
                            text: "from wttr.in, every 15 min · the place is kept in " + (Feeds.conf.path ?? "widgets.conf")
                            color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k); Layout.topMargin: 6; wrapMode: Text.Wrap
                        }
                    }

                    // ── NOOK: what the shell shows, homelab hosts ──
                    ColumnLayout {
                        id: nookTab
                        visible: Ui.controlTab === "nook"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        readonly property var hostRe: /^[A-Za-z0-9][A-Za-z0-9_.-]{0,252}(:\d{1,5})?$/
                        readonly property var nameRe: /^[A-Za-z0-9][A-Za-z0-9_.-]{0,31}$/
                        function addHost() {
                            const n = newName.text.trim(), h = newHost.text.trim();
                            if (!nookTab.nameRe.test(n)) { Feeds.confError = "name: letters, digits, '.', '_', '-' (no spaces)"; newName.focusIn(); return; }
                            if (!nookTab.hostRe.test(h)) { Feeds.confError = "host: an address or name, or host:port"; newHost.focusIn(); return; }
                            Feeds.setConf("srv", n, h);
                            Settings.set("widget.srv", true);
                            newName.text = ""; newHost.text = "";
                            newName.focusIn();
                        }

                        Label { text: "BAR // MODULES" }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 6
                            rowSpacing: 0
                            Repeater {
                                model: Settings.bar
                                Check {
                                    required property var modelData
                                    navKey: modelData.id
                                    name: modelData.name; note: modelData.note
                                    on: Settings.shown(modelData.id)
                                    onToggled: Settings.toggle(modelData.id)
                                }
                            }
                        }

                        Label { text: "BAR // LOOK" }
                        Repeater {
                            model: [{ kind: "pill", name: "pills" }, { kind: "strip", name: "strip" }, { kind: "layout", name: "layout" }]
                            Row {
                                required property var modelData
                                readonly property var styles: modelData.kind === "pill" ? Settings.pillStyles : modelData.kind === "strip" ? Settings.stripStyles : Settings.barLayouts
                                readonly property string cur: modelData.kind === "pill" ? Settings.pillStyle : modelData.kind === "strip" ? Settings.stripStyle : Settings.barLayout
                                navKey: "look:" + modelData.kind
                                name: modelData.name + "  ·  " + cur + "  " + (styles.findIndex(x => x.id === cur) + 1) + "/" + styles.length
                                note: (styles.find(x => x.id === cur) ?? {}).note ?? ""
                                onClicked: Settings.nextStyle(modelData.kind)
                            }
                        }

                        Label { text: "DESK // WIDGETS" }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 6
                            rowSpacing: 0
                            Repeater {
                                model: Settings.widgets.concat(Settings.desk)
                                Check {
                                    required property var modelData
                                    navKey: modelData.id
                                    name: modelData.name.toLowerCase(); note: modelData.note
                                    on: Settings.shown(modelData.id)
                                    onToggled: Settings.toggle(modelData.id)
                                }
                            }
                        }

                        Label { text: "SRV // HOMELAB · " + (Feeds.conf.srv ?? []).length }
                        Repeater {
                            model: Feeds.conf.srv ?? []
                            Row {
                                required property var modelData
                                navKey: "srv:" + modelData.name
                                readonly property var live: (Feeds.srv.hosts ?? []).find(h => h.name === modelData.name) ?? null
                                name: modelData.name
                                note: modelData.host + (live ? (live.up ? "  " + Math.round(live.ms) + " ms" : "  down") : "")
                                hue: live ? (live.up ? Theme.success : Theme.danger) : Theme.ink
                                action: root.armed === "srv:" + modelData.name ? "sure?" : "remove"
                                onClicked: { newName.text = modelData.name; newHost.text = modelData.host; newHost.focusIn() }
                                onActionClicked: { if (root.confirm("srv:" + modelData.name)) Feeds.unsetConf("srv", modelData.name) }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Field { id: newName; placeholder: "name"; Layout.preferredWidth: Math.round(120 * root.k); Layout.fillWidth: false; onAccepted: newHost.focusIn(); onCancelled: text = "" }
                            Field { id: newHost; placeholder: "host  or  host:port"; onAccepted: nookTab.addHost(); onCancelled: text = "" }
                            Btn { text: (Feeds.conf.srv ?? []).some(h => h.name === newName.text.trim()) ? "Save" : "Add"; hue: Theme.success; onClicked: nookTab.addHost() }
                        }

                        Mono {
                            visible: Feeds.confError !== ""
                            Layout.fillWidth: true
                            text: Feeds.confError
                            color: Theme.danger; font.pixelSize: Math.round(Theme.small * root.k); wrapMode: Text.Wrap
                        }
                        Mono {
                            Layout.fillWidth: true
                            text: "⏎ / click: on / off · a host row fills the form, del removes it · kept in ~/.config/nook/shell.json and " + (Feeds.conf.path ?? "widgets.conf")
                            color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k); Layout.topMargin: 6; wrapMode: Text.Wrap
                        }
                    }

                    // ── APPS: background apps (tray) + media ──
                    ColumnLayout {
                        visible: Ui.controlTab === "apps"
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 3

                        Label { text: "APPS // BACKGROUND · " + SystemTray.items.values.length }
                        Repeater {
                            model: SystemTray.items
                            Rectangle {
                                id: trow
                                required property var modelData
                                required property int index
                                readonly property string navKey: "tray:" + modelData.id
                                function openMenu(x, y) {
                                    const p = trow.mapToItem(null, x, y);
                                    trow.modelData.display(panel, p.x, p.y);
                                }
                                function run() {
                                    if (trow.modelData.onlyMenu || root.trayMenuOnly.includes(trow.modelData.id)) { trow.openMenu(30, trow.height); return; }
                                    trow.modelData.activate();
                                    Ui.controlOpen = false;
                                }
                                // ⏎ opens the app, m / menu key its menu
                                activeFocusOnTab: true
                                onActiveFocusChanged: if (activeFocus) root.focused(trow)
                                Component.onCompleted: root.restore(trow)
                                Keys.onPressed: e => {
                                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) trow.run();
                                    else if (e.key === Qt.Key_M || e.key === Qt.Key_Menu) trow.openMenu(30, trow.height);
                                    else return;
                                    e.accepted = true;
                                }
                                Layout.fillWidth: true
                                implicitHeight: Math.round(26 * root.k)
                                radius: Theme.radius
                                color: tArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0)
                                border.width: activeFocus ? Theme.focusRing : 0
                                border.color: Theme.focus
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                    spacing: 8
                                    Mono { text: trow.index + 1; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.preferredWidth: Math.round(14 * root.k) }
                                    IconImage { source: trow.modelData.icon; implicitSize: Math.round(16 * root.k) }
                                    Mono {
                                        text: (trow.modelData.title || trow.modelData.tooltipTitle || trow.modelData.id).toLowerCase()
                                        color: Theme.ink
                                        Layout.fillWidth: true
                                    }
                                    Mono { text: trow.modelData.status === Status.NeedsAttention ? "needs you" : trow.modelData.id.toLowerCase(); color: trow.modelData.status === Status.NeedsAttention ? Theme.warning : Theme.faint; font.pixelSize: Math.round(Theme.small * root.k); Layout.maximumWidth: Math.round(120 * root.k) }
                                }
                                MouseArea {
                                    id: tArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: m => m.button === Qt.RightButton ? trow.openMenu(m.x, m.y) : trow.run()
                                }
                            }
                        }
                        Mono { visible: SystemTray.items.values.length === 0; text: "  nothing running in the background"; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }

                        Label { text: "MEDIA // NOW"; visible: root.player !== null }
                        ColumnLayout {
                            visible: root.player !== null
                            Layout.fillWidth: true
                            spacing: 2
                            Mono { text: root.player?.trackTitle ?? ""; color: Theme.ink; font.bold: true; Layout.fillWidth: true }
                            Mono { text: (root.player?.trackArtist ?? "") + "  ·  " + (root.player?.identity ?? "").toLowerCase(); color: Theme.muted; Layout.fillWidth: true }
                            RowLayout {
                                spacing: 6
                                Btn { text: "◀◀"; hue: Theme.rose; onClicked: root.player?.previous() }
                                Btn { text: root.player?.isPlaying ? "▮▮" : "▶"; hue: Theme.rose; on: root.player?.isPlaying ?? false; onClicked: root.player?.togglePlaying() }
                                Btn { text: "▶▶"; hue: Theme.rose; onClicked: root.player?.next() }
                            }
                        }
                        Mono {
                            text: "⏎ / click: open · m / right-click: its menu"
                            color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k); Layout.topMargin: 6; Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
                    Mono {
                        Layout.margins: 10
                        Layout.leftMargin: 14
                        text: "↑↓ move · ⏎ press · ←→ level · del forget · tab / 1‥7 tabs · esc · SUPER A / C / N / ⇧B / W"
                        color: Theme.faint; font.pixelSize: Math.round(Theme.label * root.k)
                    }
                }
            }
        }
    }
}
