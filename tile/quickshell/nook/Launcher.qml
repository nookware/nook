// The hack menu (SUPER SPACE, or the λ nook button): the design system's Launcher, live.
//
//   ┌ λ NOOK banner (fire → ice, diagonal) ─────────────────────────────┐
//   │ user@host  kernel  uptime  ● status                              │
//   │ λ query|                                              3 results │
//   │ APPS // PINNED | MATCH              │ SYS // LIVE  meters, net   │
//   │ 1 ▢ terminal                 kitty  │ hexdump of what you type   │
//   │ …                                   │ the cat                    │
//   │ Lock  Sleep  Restart  Shut down                   ↑↓ nav · ⏎ run │
//   └──────────────────────────────────────────────────────────────────┘
//
// Keyboard only, the focus never leaves the prompt:
//   apps:  ↑↓ (ctrl n / p) move through every result, the list scrolls · pgup pgdn ±9 ·
//          ⏎ run · alt 1‥9 run a visible row · tab → power · esc close
//   power: ←→ ↑↓ pick · ⏎ / space press (reboot / shutdown ask with a second ⏎) ·
//          tab or esc → apps · typing goes back to the apps and searches
//   from anywhere: alt l lock · alt s sleep · alt r reboot · alt p shutdown (twice for the last two),
//          or type it: "shut", "reb", "lock", "sleep" … list the power actions first, ⏎ runs them
//
// Pinned apps come from config/apps.conf (the same list as the Plasma taskbar; apps.conf in
// this folder is a symlink to it). Typing searches every installed .desktop entry.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Scope {
    id: root
    readonly property real k: 1.4           // size of the whole panel: fonts, rows, widths
    // 0 → 1 while it opens, 1 → 0 while it closes; the window stays mapped until it is 0
    property real shown: Ui.launcherOpen ? 1 : 0
    Behavior on shown {
        NumberAnimation {
            duration: Ui.launcherOpen ? 220 : 160
            easing.type: Ui.launcherOpen ? Easing.OutCubic : Easing.InCubic
        }
    }

    property string query: ""
    property int sel: 0                     // index into results (all of them, not only the shown rows)
    property int offset: 0                  // first result shown
    property string zone: "apps"            // where the keys go: apps · power
    property int psel: 0                    // selected power button
    property var pinned: []                 // [{label, hue, entry}]
    property string armed: ""               // power button waiting for a second click
    property string kernel: ""
    property string host: ""
    property string uptime: ""

    readonly property int maxRows: 9

    IpcHandler {
        target: "launcher"
        function toggle(): void { Ui.toggleLauncher() }
        function open(): void { Ui.launcherOpen = true }
        function close(): void { Ui.launcherOpen = false }
    }

    Connections {
        target: Ui
        function onLauncherOpenChanged() {
            if (Ui.launcherOpen) {
                root.query = ""; root.sel = 0; root.offset = 0; root.armed = ""; root.zone = "apps";
                info.running = true;
                root.tabs = []; tabList.running = true;
            }
        }
    }

    // ── categories → hue + icon (one hue per category, everywhere) ──
    readonly property var pastelToNeon: ({ pink: "rose", coral: "orange", peach: "red", butter: "gold",
                                           mint: "aqua", teal: "cyan", sky: "blue", lavender: "amber", lilac: "cream" })
    function hueOf(entry) {
        const c = (entry?.categories ?? []).join(";");
        if (/TerminalEmulator|System|Settings|Monitor|HardwareSettings|PackageManager/.test(c)) return "amber";
        if (/Development|IDE|TextEditor|Building|Debugger/.test(c)) return "aqua";
        if (/WebBrowser|Network|FileTransfer|RemoteAccess/.test(c) && !/Chat|InstantMessaging|Email/.test(c)) return "blue";
        if (/Chat|InstantMessaging|Email|IRCClient|Telephony/.test(c)) return "cyan";
        if (/Audio|Video|AudioVideo|Player|Music|Graphics|Photography|Game/.test(c)) return "rose";
        if (/Security|Encryption/.test(c)) return "orange";
        if (/Clock|Calendar|Scheduling|Archiving|Compression/.test(c)) return "red";
        if (/FileManager|FileTools|Office|Viewer|Documentation|WordProcessor|Spreadsheet/.test(c)) return "gold";
        return "amber";
    }
    function iconOf(entry, hue) {
        const c = (entry?.categories ?? []).join(";");
        if (/TerminalEmulator/.test(c)) return "terminal";
        if (/Game/.test(c)) return "game";
        if (/Clock|Calendar/.test(c)) return "clock";
        return ({ amber: "settings", aqua: "code", blue: "globe", cyan: "chat", rose: "music",
                  orange: "shield", red: "clock", gold: "folder", cream: "user" })[hue] ?? "app";
    }
    function binOf(entry) {
        const cmd = (entry?.command ?? []).filter(a => !a.startsWith("%") && !a.startsWith("-") && a !== "env" && !a.includes("="));
        if (!cmd.length) return "";
        if (cmd[0].endsWith("flatpak")) return (cmd.find(a => /^[a-z]+\.[\w.]+$/i.test(a)) ?? "flatpak").split(".").pop().toLowerCase();
        return cmd[0].split("/").pop();
    }

    // ── pinned apps: config/apps.conf ──
    FileView {
        id: appsConf
        path: Quickshell.shellDir + "/apps.conf"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loadPinned()
    }
    function loadPinned() {
        const out = [];
        for (const raw of appsConf.text().split("\n")) {
            const l = raw.trim();
            if (!l || l.startsWith("#")) continue;
            if (l.startsWith("[")) break;                     // [fill] section: not shown
            const f = l.split("|").map(s => s.trim());
            if (f.length < 3) continue;
            const entry = f[2].split(/\s+/).map(id => DesktopEntries.byId(id)).find(e => e) ?? null;
            if (entry) out.push({ label: f[0], hue: root.pastelToNeon[f[1]] ?? root.hueOf(entry), entry });
        }
        root.pinned = out;
    }
    Connections { target: DesktopEntries.applications; function onValuesChanged() { root.loadPinned() } }

    // ── search: word-prefix beats substring beats keyword ──
    function score(e, q) {
        const name = (e.name ?? "").toLowerCase();
        if (name === q) return 100;
        if (name.startsWith(q)) return 80;
        if (name.split(/[\s\-_.]/).some(w => w.startsWith(q))) return 60;
        if (name.includes(q)) return 40;
        const extra = [(e.genericName ?? ""), (e.keywords ?? []).join(" "), root.binOf(e), e.id ?? ""].join(" ").toLowerCase();
        if (extra.includes(q)) return 20;
        return 0;
    }
    // ── browser tabs (bin/nook-tabs + the nook tabs extension): "@" alone lists them all,
    //    "@word" only tabs, any other query shows matching tabs below the apps ──
    property var tabs: []
    readonly property bool tabMode: /^\s*@/.test(root.query)
    Process {
        id: tabList
        command: ["nook-tabs", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const l of this.text.split("\n")) {
                    try { if (l.trim()) out.push(JSON.parse(l)); } catch (e) {}
                }
                root.tabs = out;
            }
        }
    }
    function hostOf(url) { const m = /^\w+:\/\/([^/]+)/.exec(url ?? ""); return m ? m[1].replace(/^www\./, "") : "" }
    function tabHits(q) {
        return root.tabs.filter(t => q === "" || (t.title + " " + root.hostOf(t.url)).toLowerCase().includes(q))
                        .map(t => ({ label: t.title || root.hostOf(t.url), hue: t.audible ? "gold" : "cyan", tab: t }));
    }
    function closeTab(i) {
        const r = root.results[i];
        if (!r?.tab) return;
        Quickshell.execDetached(["nook-tabs", "close", String(r.tab.id)]);
        root.tabs = root.tabs.filter(t => t.id !== r.tab.id);
    }

    readonly property var results: {
        const q = root.query.trim().toLowerCase();
        if (root.tabMode) return root.tabHits(q.slice(1).trim());
        if (q === "") return root.pinned;
        const hits = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue;
            const s = root.score(e, q);
            if (s > 0) hits.push({ s, e });
        }
        hits.sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name));
        const seen = new Set();
        return root.powerHits(q).concat(hits.filter(h => !seen.has(h.e.name) && seen.add(h.e.name))
                   .map(h => ({ label: h.e.name.toLowerCase(), hue: root.hueOf(h.e), entry: h.e })))
                   .concat(q.length >= 2 ? root.tabHits(q) : []);
    }
    onResultsChanged: { sel = 0; offset = 0 }
    onQueryChanged: armed = ""
    // keep the selection on screen
    onSelChanged: {
        if (sel < offset) offset = sel;
        else if (sel >= offset + maxRows) offset = sel - maxRows + 1;
    }
    function move(step, wrap) {
        const n = root.results.length;
        if (!n) return;
        root.sel = wrap ? (root.sel + step + n) % n : Math.max(0, Math.min(n - 1, root.sel + step));
    }

    function launch(i) {
        const r = root.results[i];
        if (!r) return;
        if (r.power) { root.pressPower(r.power); return; }
        if (r.tab) {
            Quickshell.execDetached(["nook-tabs", "activate", String(r.tab.id)]);
            Ui.launcherOpen = false;
            return;
        }
        r.entry.execute();
        Ui.launcherOpen = false;
    }

    // ── power: click once to arm, again to run (lock and sleep run at once) ──
    readonly property var power: [
        { id: "lock",     hue: "cream",  kind: "plain",   key: Qt.Key_L, cap: "L", cmd: ["loginctl", "lock-session"], confirm: false,
          words: ["lock"] },
        { id: "sleep",    hue: "cyan",   kind: "plain",   key: Qt.Key_S, cap: "S", cmd: ["systemctl", "suspend"],     confirm: false,
          words: ["sleep", "suspend"] },
        { id: "reboot",   hue: "orange", kind: "warning", key: Qt.Key_R, cap: "R", cmd: ["systemctl", "reboot"],      confirm: true,
          words: ["reboot", "restart"] },
        { id: "shutdown", hue: "red",    kind: "danger",  key: Qt.Key_P, cap: "P", cmd: ["systemctl", "poweroff"],    confirm: true,
          words: ["shutdown", "poweroff", "halt", "off"] }
    ]
    // typed power words: two letters are enough ("sh", "reb")
    function powerHits(q) {
        if (q.length < 2) return [];
        return root.power.filter(p => p.words.some(w => w.startsWith(q)))
                         .map(p => ({ label: p.id, hue: p.hue, power: p }));
    }
    function pickPower(i) {
        root.psel = (i + root.power.length) % root.power.length;
        root.armed = "";
    }
    function pressPower(p) {
        if (p.confirm && root.armed !== p.id) { root.armed = p.id; return; }
        Ui.launcherOpen = false;
        Quickshell.execDetached(p.cmd);
    }

    // header facts, read each time the menu opens
    Process {
        id: info
        command: ["sh", "-c", "uname -r; hostname -s; awk '{s=int($1); printf \"%02d:%02d:%02d\\n\", s/3600, s%3600/60, s%60}' /proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = this.text.trim().split("\n");
                root.kernel = l[0] ?? ""; root.host = l[1] ?? ""; root.uptime = l[2] ?? "";
            }
        }
    }

    // λ NOOK banner (the λ drawn in the same block font), coloured in 5-column bands that shift two
    // columns per row (fire → ice, diagonal)
    readonly property var banner: [
        "██╗      ███╗   ██╗ ██████╗  ██████╗ ██╗  ██╗",
        "╚██╗     ████╗  ██║██╔═══██╗██╔═══██╗██║ ██╔╝",
        " ╚██╗    ██╔██╗ ██║██║   ██║██║   ██║█████╔╝ ",
        " ████╗   ██║╚██╗██║██║   ██║██║   ██║██╔═██╗ ",
        "██╔╝██╗  ██║ ╚████║╚██████╔╝╚██████╔╝██║  ██╗",
        "╚═╝ ╚═╝  ╚═╝  ╚═══╝ ╚═════╝  ╚═════╝ ╚═╝  ╚═╝"
    ]
    function bannerRow(row) {
        const chars = Array.from(root.banner[row]);
        let html = "", cur = -1;
        for (let col = 0; col < chars.length; col++) {
            const k = Math.floor((col + 2 * row) / 5) % 9;
            if (k !== cur) { if (cur >= 0) html += "</span>"; html += `<span style="color:${Theme.rainbow[k]}">`; cur = k; }
            html += chars[col] === " " ? "&nbsp;" : chars[col];
        }
        return html + "</span>";
    }

    // hexdump of the query (or of "nook" while empty), 8 bytes a line, 3 lines
    function hexdump(s) {
        const bytes = Array.from(unescape(encodeURIComponent(s || "nook <3 λ"))).map(c => c.charCodeAt(0));
        while (bytes.length < 24) bytes.push([0xca, 0xfe, 0x13, 0x37, 0xbe, 0xef, 0x42, 0x00][bytes.length % 8]);
        const lines = [];
        for (let i = 0; i < 24; i += 8)
            lines.push(i.toString(16).padStart(4, "0") + "  " + bytes.slice(i, i + 8).map(b => b.toString(16).padStart(2, "0")).join(" "));
        return lines.join("\n");
    }

    // text in Geist; Art in JetBrains Mono (the banner, the hexdump, the cat: the only monospace)
    component Mono: Text {
        color: Theme.ink
        font.family: Theme.font
        font.pixelSize: Math.round(Theme.body * root.k)
        font.features: { "tnum": 1 }
    }
    component Art: Text {
        color: Theme.faint
        font.family: Theme.mono
        font.pixelSize: Math.round(Theme.label * root.k)
    }
    component Label: Mono {
        color: Theme.faint
        font.pixelSize: Math.round(Theme.label * root.k)
        font.weight: Font.DemiBold
        font.letterSpacing: Theme.tracking * root.k
        font.capitalization: Font.AllUppercase
    }
    // a 10-segment meter: lit segments ramp green → gold → orange → red, unlit ones bg-300
    component Meter: RowLayout {
        id: meter
        property string name
        property real value: 0          // 0–100
        property string unit: "%"
        spacing: Theme.gap
        Mono { text: meter.name; color: Theme.muted; font.pixelSize: Math.round(Theme.small * root.k); Layout.preferredWidth: Math.round(26 * root.k) }
        Row {
            spacing: Theme.hair
            Repeater {
                model: 10
                Rectangle {
                    id: seg
                    required property int index
                    readonly property bool lit: index < Math.round(meter.value / 10)
                    width: Math.round(8 * root.k); height: Math.round(6 * root.k)
                    radius: 1
                    color: lit ? Theme.heat(index / 9) : Theme.bg300
                    layer.enabled: lit
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: seg.color; shadowBlur: 0.4; shadowOpacity: 0.6; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                }
            }
        }
        Mono { text: Math.round(meter.value) + meter.unit; color: Theme.ink; font.pixelSize: Math.round(Theme.small * root.k) }
    }

    HyprlandFocusGrab {
        windows: [panel]
        active: Ui.launcherOpen && panel.visible
        onCleared: Ui.launcherOpen = false
    }

    PanelWindow {
        id: panel
        visible: Ui.launcherOpen || root.shown > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nook-launcher"
        WlrLayershell.keyboardFocus: Ui.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { bottom: true; left: true }
        // bottom left, lined up with the bar: the card's left edge on the λ nook pill's, and Theme.edge
        // above the bar like the gap between windows. Halo room above and to the right.
        readonly property int halo: 56
        readonly property int below: Theme.bar - (Theme.bar - Theme.pill) / 2 + Theme.edge   // Theme.edge above the pills
        mask: Region { item: card }
        implicitWidth: Theme.edge + card.width + halo
        implicitHeight: halo + card.implicitHeight + below
        color: "transparent"
        onVisibleChanged: if (visible) focusTimer.restart()
        // the layer surface takes keyboard focus a moment after it maps
        Timer { id: focusTimer; interval: 50; onTriggered: input.forceActiveFocus() }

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
            x: Theme.edge; y: panel.halo
            width: Math.round(540 * root.k)
            implicitHeight: body.implicitHeight
            radius: Theme.radiusLg
            color: Theme.bg100
            border.width: 1
            border.color: Theme.focus
            clip: true

            ColumnLayout {
                id: body
                width: parent.width
                spacing: 0

                // ── header: banner + who ──
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.bottomMargin: 10
                    spacing: 10
                    Column {
                        Repeater {
                            model: root.banner.length
                            Text {
                                required property int index
                                textFormat: Text.RichText
                                text: root.bannerRow(index)
                                font.family: Theme.mono
                                font.pixelSize: Math.round(10 * root.k)
                                lineHeightMode: Text.FixedHeight
                                lineHeight: Math.round(11 * root.k)
                            }
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true; shadowColor: Theme.red
                            shadowBlur: 0.35; shadowOpacity: 0.3
                            shadowHorizontalOffset: 0; shadowVerticalOffset: 0
                        }
                    }
                    RowLayout {
                        spacing: 12
                        Text {
                            text: (Quickshell.env("USER") ?? "root") + "@" + (root.host || "nook")
                            color: Theme.ink; font.family: Theme.font; font.pixelSize: Math.round(Theme.title * root.k); font.weight: Font.DemiBold
                        }
                        Mono { text: "kernel " + root.kernel.split("-")[0]; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
                        Mono { text: "up " + root.uptime; color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k) }
                        RowLayout {
                            spacing: 6
                            Rectangle {
                                implicitWidth: Theme.status; implicitHeight: Theme.status; radius: 1; color: Theme.success
                                layer.enabled: true
                                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.success; shadowBlur: 0.5; shadowOpacity: 0.8; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                            }
                            Mono { text: "hyprland"; color: Theme.muted; font.pixelSize: Math.round(Theme.small * root.k) }
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line; opacity: 0.8 }

                // ── search field: the red λ mark, the query, a cyan caret, the result count ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.topMargin: 12
                    Layout.bottomMargin: 12
                    implicitHeight: Math.round(40 * root.k * 0.85)
                    radius: Theme.radius
                    color: Theme.bg200
                    border.width: 1
                    border.color: Theme.line
                    RowLayout {
                        anchors { fill: parent; leftMargin: Theme.pad; rightMargin: Theme.pad }
                        spacing: 10
                        Mono { text: "λ"; color: Theme.accent; font.weight: Font.DemiBold; font.pixelSize: Math.round(Theme.title * root.k) }
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: input.implicitHeight
                            Mono {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: input.text === ""
                                text: "Search apps, tabs, power"
                                color: Theme.faint
                                font.pixelSize: Math.round(Theme.title * root.k * 0.9)
                            }
                        TextInput {
                            id: input
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            text: root.query
                            onTextChanged: root.query = text
                            focus: true
                            color: Theme.ink
                            selectionColor: Theme.focus
                            selectedTextColor: Theme.inkOnAccent
                            font.family: Theme.font
                            font.pixelSize: Math.round(Theme.title * root.k * 0.9)
                            cursorDelegate: Rectangle {
                                width: 2
                                color: Theme.focus
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite; running: Ui.launcherOpen
                                    NumberAnimation { to: 1; duration: 0 } PauseAnimation { duration: 525 }
                                    NumberAnimation { to: 0; duration: 0 } PauseAnimation { duration: 525 }
                                }
                            }
                            Connections {
                                target: Ui
                                function onLauncherOpenChanged() { if (Ui.launcherOpen) { input.text = ""; input.forceActiveFocus(); } }
                            }
                            Keys.onPressed: e => {
                                const k = e.key, ctrl = e.modifiers & Qt.ControlModifier;
                                const altPower = (e.modifiers & Qt.AltModifier) ? root.power.find(p => p.key === k) : null;
                                if (altPower) {
                                    root.zone = "power";
                                    root.psel = root.power.indexOf(altPower);
                                    root.pressPower(altPower);
                                } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
                                    root.zone = root.zone === "apps" ? "power" : "apps";
                                    root.armed = "";
                                } else if (root.zone === "power") {
                                    if (k === Qt.Key_Escape) { root.zone = "apps"; root.armed = ""; }
                                    else if (k === Qt.Key_Left || k === Qt.Key_Up) root.pickPower(root.psel - 1);
                                    else if (k === Qt.Key_Right || k === Qt.Key_Down) root.pickPower(root.psel + 1);
                                    else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.pressPower(root.power[root.psel]);
                                    // anything else is typing: back to the apps, the prompt takes the key
                                    else { if (e.text !== "") { root.zone = "apps"; root.armed = ""; } return; }
                                } else {
                                    if (k === Qt.Key_Escape) Ui.launcherOpen = false;
                                    else if (k === Qt.Key_Down || (ctrl && k === Qt.Key_N)) root.move(1, true);
                                    else if (k === Qt.Key_Up || (ctrl && k === Qt.Key_P)) root.move(-1, true);
                                    else if (k === Qt.Key_PageDown) root.move(root.maxRows, false);
                                    else if (k === Qt.Key_PageUp) root.move(-root.maxRows, false);
                                    else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.launch(root.sel);
                                    else if (ctrl && k === Qt.Key_W) root.closeTab(root.sel);
                                    else if ((e.modifiers & Qt.AltModifier) && k >= Qt.Key_1 && k <= Qt.Key_9) root.launch(root.offset + k - Qt.Key_1);
                                    else return;
                                }
                                e.accepted = true;
                            }
                        }
                        }
                        Mono {
                            visible: root.query !== ""
                            text: root.results.length + (root.results.length === 1 ? " result" : " results")
                            color: Theme.faint
                            font.pixelSize: Math.round(Theme.small * root.k)
                        }
                    }
                }

                // ── two columns: apps | sys ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.bottomMargin: 12
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: Math.round(300 * root.k)
                        Layout.alignment: Qt.AlignTop
                        spacing: 1
                        Label {
                            text: (root.tabMode ? "TABS // " + root.results.length + "  ⏎ show · ctrl w close"
                                   : root.query === "" ? "APPS // PINNED" : "APPS // MATCH · " + root.results.length)
                                  + (root.results.length > root.maxRows ? "  ·  " + (root.offset + 1) + "–" + Math.min(root.results.length, root.offset + root.maxRows) : "")
                            Layout.bottomMargin: 5
                        }
                        Repeater {
                            model: root.results.slice(root.offset, root.offset + root.maxRows)
                            Rectangle {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property int at: root.offset + index
                                readonly property bool selected: at === root.sel && root.zone === "apps"
                                readonly property color hue: Theme[modelData.hue] ?? Theme.amber
                                Layout.fillWidth: true
                                implicitHeight: Math.round(Theme.control * root.k * 0.86)
                                radius: Theme.radius
                                color: selected ? Theme.soft(Theme.focus) : rowArea.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0)
                                Behavior on color { ColorAnimation { duration: Theme.fast } }
                                // the current row: a 2px cyan edge on the left
                                Rectangle {
                                    visible: row.selected
                                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                    width: Theme.focusRing
                                    color: Theme.focus
                                }
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                    spacing: 10
                                    // alt + this number runs the row
                                    Mono {
                                        text: row.index + 1
                                        color: row.selected ? Theme.focus : Theme.faint
                                        font.pixelSize: Math.round(Theme.small * root.k)
                                        Layout.preferredWidth: Math.round(10 * root.k)
                                    }
                                    Image {
                                        source: Icons.url(row.modelData.power ? "power" : row.modelData.tab ? "globe" : root.iconOf(row.modelData.entry, row.modelData.hue), row.hue.toString())
                                        sourceSize: Qt.size(Math.round(16 * root.k), Math.round(16 * root.k))
                                        Layout.preferredWidth: Math.round(16 * root.k); Layout.preferredHeight: Math.round(16 * root.k)
                                        layer.enabled: true
                                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: row.hue; shadowBlur: 0.4; shadowOpacity: 0.6; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                                    }
                                    Mono {
                                        readonly property bool armedRow: !!row.modelData.power && root.armed === row.modelData.power.id
                                        text: row.modelData.label + (armedRow ? "?" : "")
                                        color: armedRow ? Theme.danger : Theme.ink
                                        font.weight: row.selected || armedRow ? Font.DemiBold : Font.Normal
                                        Layout.fillWidth: true; elide: Text.ElideRight
                                    }
                                    Mono {
                                        text: row.modelData.tab ? root.hostOf(row.modelData.tab.url)
                                            : !row.modelData.power ? root.binOf(row.modelData.entry)
                                            : root.armed === row.modelData.power.id ? "⏎ again" : "alt " + row.modelData.power.cap.toLowerCase()
                                        color: row.modelData.power && root.armed === row.modelData.power.id ? Theme.danger : Theme.faint
                                        font.pixelSize: Math.round(Theme.small * root.k)
                                        Layout.maximumWidth: Math.round(90 * root.k); elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    id: rowArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: { root.sel = row.at; root.zone = "apps" }
                                    onClicked: root.launch(row.at)
                                }
                            }
                        }
                        Mono {
                            visible: root.results.length === 0
                            text: root.query === "" ? "no pinned apps · edit config/apps.conf" : "λ: command not found: " + root.query
                            color: root.query === "" ? Theme.faint : Theme.warning
                            font.pixelSize: Math.round(Theme.small * root.k)
                            Layout.leftMargin: 6
                        }
                        Mono {
                            readonly property int below: root.results.length - root.offset - root.maxRows
                            visible: root.results.length > root.maxRows
                            text: (below > 0 ? "↓ " + below + " more" : "end of list") + (root.offset > 0 ? " · ↑ " + root.offset + " above" : "")
                            color: Theme.faint; font.pixelSize: Math.round(Theme.small * root.k)
                            Layout.leftMargin: 6
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: Math.round(196 * root.k)
                        Layout.maximumWidth: Math.round(196 * root.k)
                        Layout.alignment: Qt.AlignTop
                        spacing: 2
                        Label { text: "SYS // LIVE"; Layout.bottomMargin: 5 }
                        Meter { name: "cpu"; value: Stats.cpu }
                        Meter { name: "ram"; value: Stats.ram }
                        Meter { name: "gpu"; value: Stats.gpu }
                        Meter { name: "tmp"; value: Math.min(100, Stats.temp); unit: "°" }
                        Text {
                            textFormat: Text.RichText
                            font.family: Theme.font; font.pixelSize: Math.round(Theme.small * root.k)
                            text: `<span style="color:${Theme.muted}">net&nbsp;&nbsp;</span><span style="color:${Theme.ink}">↓ ${Stats.rate(Stats.rx)}&nbsp;&nbsp;↑ ${Stats.rate(Stats.tx)}</span>`
                        }
                        Text {
                            textFormat: Text.RichText
                            font.family: Theme.font; font.pixelSize: Math.round(Theme.small * root.k)
                            text: `<span style="color:${Theme.muted}">ws&nbsp;&nbsp;&nbsp;</span><span style="color:${Theme.ink}">${Hyprland.workspaces.values.length} open · on ${Hyprland.focusedMonitor?.activeWorkspace?.id ?? "?"}</span>`
                        }
                        Art {
                            Layout.topMargin: 8
                            text: root.hexdump(root.query)
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Math.round(14 * root.k)
                        }
                        Art {
                            Layout.topMargin: 8
                            text: " /\\_/\\  \n( o.o ) \n > ^ <  \n/  λ  \\ "
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Math.round(11 * root.k)
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line; opacity: 0.8 }

                // ── footer: power buttons. Lock and sleep are plain, restart is caution (orange outline),
                //    shut down is destructive (red outline); armed they fill solid and glow ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.topMargin: 10
                    Layout.bottomMargin: 12
                    spacing: 6
                    Repeater {
                        model: root.power
                        Rectangle {
                            id: pw
                            required property var modelData
                            required property int index
                            readonly property bool plain: modelData.kind === "plain"
                            readonly property color hue: modelData.kind === "danger" ? Theme.danger : modelData.kind === "warning" ? Theme.warning : Theme.ink
                            readonly property bool armedHere: root.armed === modelData.id
                            readonly property bool picked: root.zone === "power" && root.psel === index
                            implicitWidth: pwText.implicitWidth + pwKey.implicitWidth + 24
                            implicitHeight: Math.round(Theme.controlSm * root.k)
                            radius: Theme.radius
                            color: armedHere ? hue
                                 : plain ? (pwArea.containsMouse ? Theme.bg300 : Theme.bg200)
                                 : pwArea.containsMouse ? Theme.soft(hue) : Theme.alpha(hue, 0)
                            border.width: picked ? Theme.focusRing : 1
                            border.color: picked ? Theme.focus : armedHere ? hue : plain ? Theme.line : hue
                            Behavior on color { ColorAnimation { duration: Theme.fast } }
                            layer.enabled: armedHere
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: pw.hue; shadowBlur: 0.7; shadowOpacity: 0.6; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Mono {
                                    id: pwText
                                    readonly property string word: ({ lock: "Lock", sleep: "Sleep", reboot: "Restart", shutdown: "Shut down" })[pw.modelData.id]
                                    text: pw.armedHere ? word + "?" : word
                                    color: pw.armedHere ? Theme.inkOnAccent : pw.hue
                                    font.pixelSize: Math.round(Theme.small * root.k)
                                    font.weight: Font.DemiBold
                                }
                                // the alt key, as a faint cap
                                Mono {
                                    id: pwKey
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "alt " + pw.modelData.cap.toLowerCase()
                                    color: pw.armedHere ? Theme.inkOnAccent : Theme.faint
                                    font.pixelSize: Math.round(Theme.label * root.k)
                                }
                            }
                            MouseArea { id: pwArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.pressPower(pw.modelData) }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Mono {
                        text: root.zone === "power"
                            ? (root.armed !== "" ? "⏎ again: " + root.armed : "←→ ⏎ · tab apps")
                            : root.armed !== "" ? "⏎ again: " + root.armed
                            : "↑↓ ⏎ · tab power"
                        color: root.armed !== "" ? Theme.danger : Theme.faint
                        font.pixelSize: Math.round(Theme.label * root.k)
                    }
                }
            }
        }
    }
}
