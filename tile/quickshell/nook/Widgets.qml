// Desktop widgets on the bottom layer, stacked top-right on every screen:
//   A: TIME // LOCAL (NOOK shadow-block digits) · SYS // LIVE (cpu/ram/gpu/vram arc gauges, disk heat bar, net graph) · NOW // PLAYING
//   B: WX // OUTSIDE · SRV // HOMELAB (hosts + service checks) · CAL // NEXT · MENSA // X · PROC // TOP
//      GIT // DIRTY · TODO // NEXT (PRs, reviews, CalDAV tasks) · VULN // HOMELAB (CVEs, image updates, apt)   (Feeds.qml, bin/nook-feed)
// The order follows what matters right now: each widget gets a relevance score (lunch → mensa, an
// event within the hour → calendar, a host down → homelab, sustained load → sys and top …), and
// the widgets are dealt by score into two columns of about equal height on landscape screens, one
// column on portrait screens. It re-sorts when the ranking changes and every 10 min, not on every
// small change in height, so nothing jumps around.
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Scope {
    id: root
    SystemClock { id: clock; precision: SystemClock.Minutes }

    // 6-row shadow-block font, same style as the NOOK wallpaper banner
    readonly property var glyphs: ({
        "0": [" ██████╗ ", "██╔═████╗", "██║██╔██║", "████╔╝██║", "╚██████╔╝", " ╚═════╝ "],
        "1": [" ██╗", "███║", "╚██║", " ██║", " ██║", " ╚═╝"],
        "2": ["██████╗ ", "╚════██╗", " █████╔╝", "██╔═══╝ ", "███████╗", "╚══════╝"],
        "3": ["██████╗ ", "╚════██╗", " █████╔╝", " ╚═══██╗", "██████╔╝", "╚═════╝ "],
        "4": ["██╗  ██╗", "██║  ██║", "███████║", "╚════██║", "     ██║", "     ╚═╝"],
        "5": ["███████╗", "██╔════╝", "███████╗", "╚════██║", "███████║", "╚══════╝"],
        "6": [" ██████╗ ", "██╔════╝ ", "███████╗ ", "██╔═══██╗", "╚██████╔╝", " ╚═════╝ "],
        "7": ["███████╗", "╚════██║", "    ██╔╝", "   ██╔╝ ", "   ██║  ", "   ╚═╝  "],
        "8": [" █████╗ ", "██╔══██╗", "╚█████╔╝", "██╔══██╗", "╚█████╔╝", " ╚════╝ "],
        "9": [" █████╗ ", "██╔══██╗", "╚██████║", " ╚═══██║", " █████╔╝", " ╚════╝ "],
        ":": ["   ", "██╗", "╚═╝", "██╗", "╚═╝", "   "]
    })
    function blockRows(s) {
        const rows = ["", "", "", "", "", ""];
        for (const ch of s)
            for (let r = 0; r < 6; r++)
                rows[r] += root.glyphs[ch][r] + " ";
        return rows;
    }
    // fire → ice, one hue per row (matches the wallpaper banner)
    readonly property var clockHues: [Theme.rose, Theme.red, Theme.orange, Theme.gold, Theme.aqua, Theme.cyan]

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property int colW: 380

    // what shows: picked in the control center's nook tab (Settings), and only with data to show
    readonly property bool showTime: Settings.shown("widget.time")
    readonly property bool showSys: Settings.shown("widget.sys")
    readonly property bool showMedia: Settings.shown("widget.media") && player !== null
    readonly property bool showWeather: Settings.shown("widget.weather") && Feeds.weather.ok === true
    readonly property bool showSrv: Settings.shown("widget.srv") && (Feeds.srv.hosts ?? []).length > 0
    readonly property bool showCal: Settings.shown("widget.cal")
        && (Feeds.cal.ok === true || (Feeds.cal.error ?? "").indexOf("no [cal]") < 0)
    readonly property bool showMensa: Settings.shown("widget.mensa")
        && (Feeds.mensa.ok === true || (Feeds.mensa.error ?? "").indexOf("no [mensa]") < 0)
    readonly property bool showProc: Settings.shown("widget.proc")
    readonly property bool showGit: Settings.shown("widget.git") && (Feeds.git.repos ?? []).length > 0
    readonly property bool showTodo: Settings.shown("widget.todo") && Feeds.todo.ok === true
        && ((Feeds.todo.prs ?? []).length + (Feeds.todo.tasks ?? []).length + (Feeds.todo.errors ?? []).length) > 0
    readonly property bool showVuln: Settings.shown("widget.vuln")
        && (Feeds.vuln.ok === true || (Feeds.vuln.error ?? "").indexOf("no [vuln]") < 0)
    // every scanned image of every host, with its host
    readonly property var vulnImages: (Feeds.vuln.hosts ?? []).reduce((a, h) => a.concat(h.images ?? []), [])
    function vulnCount(sev, fixOnly) {
        return root.vulnImages.reduce((a, i) => a + ((((fixOnly ? i.fixable : i.counts) ?? {})[sev]) ?? 0), 0);
    }
    // how urgent an image is: fixable criticals first, then criticals, fixable highs, an update waiting
    function vulnRank(i) {
        const c = i.counts ?? {}, f = i.fixable ?? {};
        return (f.critical ?? 0) * 1000 + (c.critical ?? 0) * 200 + (f.high ?? 0) * 20 + (c.high ?? 0) + (i.update ? 5 : 0);
    }
    // a task due by the end of today (or overdue)
    function dueSoon(t) {
        if (!t.due) return false;
        const end = new Date(clock.date); end.setHours(23, 59, 59);
        return t.due <= end.getTime() / 1000;
    }

    // ── relevance: higher = nearer the top ──
    readonly property real cpuAvg: {
        const h = Stats.cpuHist ?? [];
        return h.length ? h.reduce((a, b) => a + b, 0) / h.length : 0;
    }
    function score(key) {
        const d = clock.date, now = d.getTime() / 1000;
        const hour = d.getHours() + d.getMinutes() / 60;
        const weekday = d.getDay() >= 1 && d.getDay() <= 5;
        switch (key) {
        case "time":  return 100;
        case "srv":   return (Feeds.srv.hosts ?? []).some(h => !h.up || (h.services ?? []).some(x => !x.up)) ? 95 : 35;
        case "cal": {
            const e = (Feeds.cal.events ?? [])[0];
            if (!e) return Feeds.cal.ok === true ? 15 : 30;       // an error stays visible
            const wait = e.start - now;
            return e.start <= now || wait <= 3600 ? 93 : wait <= 6 * 3600 ? 60 : 30;
        }
        case "mensa": return Feeds.mensa.ok !== true ? 30
                           : weekday && hour >= 10.5 && hour < 14.5 ? 90       // lunch
                           : weekday && hour >= 8 && hour < 10.5 ? 55 : 20;
        case "sys":   return root.cpuAvg >= 75 || Stats.temp >= 80 ? 88 : 50;
        case "media": return root.player?.isPlaying ? 85 : 25;
        case "weather": return (Feeds.weather.next ?? []).slice(0, 3).some(x => x.rain >= 50) ? 70 : 40;
        case "proc":  return root.cpuAvg >= 60 ? 80 : 15;
        case "git":   return (Feeds.git.repos ?? []).some(r => r.ahead >= 5 || r.changed >= 20) ? 45 : 22;
        case "vuln":  return root.vulnCount("critical", true) > 0 ? 72
                           : (Feeds.vuln.hosts ?? []).some(h => (h.apt?.security ?? 0) > 0) ? 50 : 18;
        case "todo":  return (Feeds.todo.prs ?? []).some(p => p.kind === "review") || (Feeds.todo.tasks ?? []).some(t => root.dueSoon(t)) ? 75 : 38;
        }
        return 0;
    }
    // the widgets that show, best first (ties keep this order)
    readonly property var ranked: {
        const shown = [["time", showTime], ["sys", showSys], ["media", showMedia], ["weather", showWeather],
                       ["srv", showSrv], ["cal", showCal], ["mensa", showMensa], ["proc", showProc],
                       ["git", showGit], ["todo", showTodo], ["vuln", showVuln]];
        return shown.filter(x => x[1]).map(x => x[0])
                    .map((k, i) => ({ k, i, s: root.score(k) }))
                    .sort((a, b) => b.s - a.s || a.i - b.i)
                    .map(x => x.k);
    }
    readonly property string rankSig: ranked.join(" ")

    // weather hue names from nook-feed → Theme colours
    function hue(n) { return Theme[n] ?? Theme.muted }
    // a dish's kind from nook-feed mensa → its hue: plants green-ish, fish blue, meat stays quiet
    function dishHue(kind) {
        return kind === "vegan" ? Theme.green : kind === "veggie" ? Theme.gold : kind === "fisch" ? Theme.blue : Theme.muted;
    }
    // "today", "tmrw", or the weekday
    function dayLabel(ts) {
        const d = new Date(ts * 1000), n = clock.date;
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
        const diff = Math.round((day(d) - day(n)) / 86400000);
        return diff === 0 ? "today" : diff === 1 ? "tmrw" : Qt.formatDate(d, "ddd").toLowerCase();
    }
    // ISO 8601 week (Qt's date formats have no week token)
    function isoWeek(date) {
        const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
        d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7));
        return Math.ceil(((d - Date.UTC(d.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
    }
    function until(sec) {
        const m = Math.max(0, Math.round(sec / 60));
        return m < 60 ? m + "m" : m < 1440 ? Math.floor(m / 60) + "h " + (m % 60) + "m" : Math.floor(m / 1440) + "d";
    }

    // PROC // TOP: first click arms a row, a second click within 3 s sends SIGTERM.
    // The session itself is never offered.
    readonly property var protectedProcs: ["Hyprland", "qs", "quickshell", "Xwayland", "systemd", "pipewire", "wireplumber", "sddm", "kwin_wayland"]
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function tapKill(pid, safe) {
        if (safe) return;
        if (root.armed === pid) {
            Quickshell.execDetached(["kill", pid]);
            root.armed = "";
            disarm.stop();
        } else {
            root.armed = pid;
            disarm.restart();
        }
    }

    // card: surface-glass, radius-md, 1px line; a SectionLabel header (AREA // WHAT, a hairline)
    // with the status on the right
    component Panel: Rectangle {
        id: panel
        property string title
        property string status
        property color statusHue: Theme.faint
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: col.implicitHeight + 2 * Theme.pad
        radius: Theme.radius
        color: Theme.alpha(Theme.bg100, Theme.glass)
        border.width: 1
        border.color: Theme.line
        ColumnLayout {
            id: col
            anchors { fill: parent; margins: Theme.pad }
            spacing: Theme.gap
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.gap
                Text { text: panel.title; color: Theme.faint; font.family: Theme.font; font.pixelSize: Theme.label; font.weight: Font.DemiBold; font.letterSpacing: Theme.tracking; font.capitalization: Font.AllUppercase }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
                Text { visible: panel.status !== ""; text: panel.status; color: panel.statusHue; font.family: Theme.font; font.pixelSize: Theme.small; font.features: { "tnum": 1 } }
            }
            ColumnLayout { id: inner; Layout.fillWidth: true; spacing: 4 }
        }
    }
    // text in Geist with tabular figures; Art for the ASCII parts (block digits, braille sparklines)
    component Mono: Text {
        color: Theme.muted
        font.family: Theme.font
        font.pixelSize: Theme.small
        font.features: { "tnum": 1 }
    }
    component Art: Text {
        color: Theme.muted
        font.family: Theme.mono
        font.pixelSize: Theme.small
    }
    // a status square (squares, never dots); hollow = a group
    component Mark: Rectangle {
        property color hue: Theme.muted
        property bool hollow: false
        implicitWidth: Theme.status; implicitHeight: Theme.status
        radius: 1
        color: hollow ? "transparent" : hue
        border.width: hollow ? 1 : 0
        border.color: hue
    }
    // a small square-ended bar for a value in a row: heat-ramp hue, soft glow
    component MiniBar: Rectangle {
        property real value: 0                   // 0–100
        implicitWidth: 56; implicitHeight: 6
        radius: 1
        color: Theme.bg300
        Rectangle {
            id: mbFill
            height: parent.height
            width: parent.width * Math.max(0, Math.min(100, parent.value)) / 100
            radius: 1
            color: root.heat(parent.value / 100)
        }
    }

    // the heat ramp, a traffic light for load: green · gold · orange · red
    readonly property var heatStops: [[0, Theme.green], [0.5, Theme.gold], [0.75, Theme.orange], [1, Theme.red]]
    function heat(t) {
        t = Math.max(0, Math.min(1, t));
        const s = root.heatStops;
        for (let i = 1; i < s.length; i++) {
            if (t <= s[i][0]) {
                const a = s[i - 1], b = s[i], k = (t - a[0]) / (b[0] - a[0]);
                return Qt.rgba(a[1].r + (b[1].r - a[1].r) * k, a[1].g + (b[1].g - a[1].g) * k,
                               a[1].b + (b[1].b - a[1].b) * k, 1);
            }
        }
        return s[s.length - 1][1];
    }

    // a 270° arc for one headline value, in the heat-ramp hue of the value, glowing. The value sits
    // centred in the ring, the label below the ring (never inside the arc's opening), then the sub line.
    component Gauge: Item {
        id: g
        property real value: 0
        property string label
        property string sub: ""
        property color subHue: Theme.faint
        property real shown: value
        Behavior on shown { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        readonly property color hot: root.heat(shown / 100)
        onShownChanged: arc.requestPaint()
        onHotChanged: arc.requestPaint()
        Layout.fillWidth: true
        // the sub line always takes its room, so gauges with and without one line up in a row
        implicitHeight: arc.height + 4 + labelText.implicitHeight + subText.implicitHeight
        Canvas {
            id: arc
            width: 78; height: 78
            anchors.horizontalCenter: parent.horizontalCenter
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2, cy = height / 2, r = width / 2 - 5;
                const start = 0.75 * Math.PI, span = 1.5 * Math.PI;
                ctx.lineWidth = 6;
                ctx.lineCap = "butt";
                ctx.strokeStyle = Theme.bg300.toString();
                ctx.beginPath(); ctx.arc(cx, cy, r, start, start + span); ctx.stroke();
                const v = Math.max(0, Math.min(1, g.shown / 100));
                if (v > 0) {
                    ctx.strokeStyle = g.hot.toString();
                    ctx.beginPath(); ctx.arc(cx, cy, r, start, start + span * v); ctx.stroke();
                }
            }
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: g.hot
                shadowBlur: 0.6; shadowOpacity: 0.55
                shadowHorizontalOffset: 0; shadowVerticalOffset: 0
            }
        }
        Text {
            anchors.centerIn: arc
            text: Math.round(g.shown) + "%"
            color: Theme.ink
            font { family: Theme.font; pixelSize: 20; weight: Font.DemiBold; features: { "tnum": 1 } }
        }
        Text {
            id: labelText
            anchors { horizontalCenter: arc.horizontalCenter; top: arc.bottom; topMargin: 4 }
            text: g.label
            color: Theme.faint
            font { family: Theme.font; pixelSize: Theme.label; weight: Font.DemiBold; letterSpacing: Theme.tracking; capitalization: Font.AllUppercase }
        }
        Text {
            id: subText
            opacity: g.sub !== "" ? 1 : 0
            anchors { horizontalCenter: arc.horizontalCenter; top: labelText.bottom }
            text: g.sub || " "
            color: g.subHue
            font { family: Theme.font; pixelSize: Theme.label; features: { "tnum": 1 } }
        }
    }

    // a straight row of heat segments
    component HeatBar: Item {
        id: hb
        property real value: 0
        property int n: 30
        property real shown: value
        Behavior on shown { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        Layout.fillWidth: true
        implicitHeight: 8
        Row {
            anchors.fill: parent
            spacing: 2
            Repeater {
                model: hb.n
                Rectangle {
                    required property int index
                    readonly property bool lit: index < Math.round(hb.shown / 100 * hb.n)
                    width: (hb.width - (hb.n - 1) * 2) / hb.n
                    height: hb.height
                    radius: 1
                    color: lit ? root.heat(index / (hb.n - 1)) : Theme.bg300
                }
            }
        }
    }

    // down as a filled blue area, up as a rose line, on one shared scale
    component NetGraph: Canvas {
        id: ng
        property var down: []
        property var up: []
        Layout.fillWidth: true
        implicitHeight: 34
        onDownChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const d = ng.down, u = ng.up, n = 24;
            const max = Math.max(1, ...d, ...u) * 1.1;
            const x = i => width * i / (n - 1), y = v => height - 1 - (height - 2) * v / max;
            const off = n - d.length;
            if (d.length > 1) {
                const grad = ctx.createLinearGradient(0, 0, 0, height);
                grad.addColorStop(0, Theme.alpha(Theme.blue, 0.55).toString());
                grad.addColorStop(1, Theme.alpha(Theme.blue, 0.02).toString());
                ctx.beginPath();
                ctx.moveTo(x(off), height);
                d.forEach((v, i) => ctx.lineTo(x(off + i), y(v)));
                ctx.lineTo(x(n - 1), height);
                ctx.closePath();
                ctx.fillStyle = grad;
                ctx.fill();
                ctx.beginPath();
                d.forEach((v, i) => i ? ctx.lineTo(x(off + i), y(v)) : ctx.moveTo(x(off + i), y(v)));
                ctx.strokeStyle = Theme.blue.toString();
                ctx.lineWidth = 1.5;
                ctx.stroke();
            }
            const uo = n - u.length;
            if (u.length > 1) {
                ctx.beginPath();
                u.forEach((v, i) => i ? ctx.lineTo(x(uo + i), y(v)) : ctx.moveTo(x(uo + i), y(v)));
                ctx.strokeStyle = Theme.rose.toString();
                ctx.lineWidth = 1.2;
                ctx.stroke();
            }
            // baseline
            ctx.strokeStyle = Theme.line.toString();
            ctx.lineWidth = 1;
            ctx.beginPath(); ctx.moveTo(0, height - 0.5); ctx.lineTo(width, height - 0.5); ctx.stroke();
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool portrait: modelData.height > modelData.width
            screen: modelData
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "nook-widgets"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; right: true }
            margins { top: 48; right: 56 }
            // landscape: two columns (live + info on the right, the new feeds left of it);
            // portrait: one tall column next to the cheatsheet
            visible: root.ranked.length > 0
            property bool twoCols: false
            implicitWidth: twoCols ? 2 * root.colW + 16 : root.colW
            implicitHeight: grid.implicitHeight
            color: "transparent"

            // deal the widgets: best first, each into the shorter column (the right one on a tie);
            // portrait screens, or a single widget, get one column
            function place() {
                const panels = { time: timePanel, sys: sysPanel, media: mediaPanel, weather: wxPanel,
                                 srv: srvPanel, cal: calPanel, mensa: mensaPanel, proc: procPanel,
                                 git: gitPanel, todo: todoPanel, vuln: vulnPanel };
                const tall = {};                                   // measured where they are laid out now
                for (const k in panels) tall[k] = panels[k].implicitHeight;
                for (const k in panels) panels[k].parent = pool;
                const two = !win.portrait && root.ranked.length > 1;
                const h = [0, 0];
                for (const k of root.ranked) {
                    const c = two && h[1] < h[0] ? 1 : 0;
                    panels[k].parent = c === 0 ? colRight : colLeft;
                    h[c] += tall[k] + 16;
                }
                win.twoCols = two;
            }
            Connections { target: root; function onRankSigChanged() { win.place() } }
            onPortraitChanged: place()
            Timer { interval: 10 * 60000; running: true; repeat: true; onTriggered: win.place() }
            Component.onCompleted: Qt.callLater(win.place)
            Item { id: pool; visible: false }

            GridLayout {
                id: grid
                width: parent.width
                columns: win.portrait ? 1 : 2
                layoutDirection: win.portrait ? Qt.LeftToRight : Qt.RightToLeft
                columnSpacing: 16
                rowSpacing: 16

                // ── the right column (the only one on portrait screens); place() fills both ──
                ColumnLayout {
                    id: colRight
                    visible: children.length > 0
                    Layout.preferredWidth: root.colW
                    Layout.alignment: Qt.AlignTop
                    spacing: 16

                    Panel {
                        id: timePanel
                        visible: root.showTime
                        title: "TIME // LOCAL"
                        status: "wk" + root.isoWeek(clock.date)
                        statusHue: Theme.accent
                        // the digits fill the panel's width: the font size follows from the longest row
                        TextMetrics {
                            id: clockMetrics
                            font.family: Theme.mono
                            font.pixelSize: 100
                            text: root.blockRows(Qt.formatDateTime(clock.date, "HH:mm"))
                                      .reduce((a, b) => b.replace(/\s+$/, "").length > a.length ? b.replace(/\s+$/, "") : a, "")
                        }
                        Column {
                            id: clockDigits
                            readonly property real px: Math.max(8, Math.floor(100 * (timePanel.width - 2 * Theme.pad - 4)
                                                                          / Math.max(1, clockMetrics.advanceWidth) * 10) / 10)
                            Layout.alignment: Qt.AlignHCenter
                            Repeater {
                                model: root.blockRows(Qt.formatDateTime(clock.date, "HH:mm"))
                                Text {
                                    required property string modelData
                                    required property int index
                                    text: modelData.replace(/\s+$/, "")
                                    color: root.clockHues[index]
                                    font.family: Theme.mono
                                    font.pixelSize: clockDigits.px
                                    lineHeight: 1.0
                                }
                            }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true; shadowColor: Theme.red
                                shadowBlur: 0.8; shadowOpacity: 0.45
                                shadowHorizontalOffset: 0; shadowVerticalOffset: 0
                            }
                        }
                        Mono {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.formatDateTime(clock.date, "dddd · dd.MM.yyyy").toLowerCase()
                        }
                    }

                    Panel {
                        id: sysPanel
                        readonly property bool hasGpu: Stats.vramTotal > 0
                        visible: root.showSys
                        title: "SYS // LIVE"
                        status: hasGpu && Stats.gpuWatt > 0 ? Stats.gpuWatt + "w" : ""
                        statusHue: Theme.amber
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Gauge {
                                value: Stats.cpu; label: "CPU"
                                sub: Stats.temp > 0 ? Stats.temp + "°c" : ""
                                subHue: Stats.temp >= 80 ? Theme.danger : Theme.faint
                            }
                            Gauge { value: Stats.ram; label: "RAM" }
                            Gauge {
                                visible: sysPanel.hasGpu
                                value: Stats.gpu; label: "GPU"
                                sub: Stats.gpuTemp + "°c"
                                subHue: Stats.gpuTemp >= 80 ? Theme.danger : Theme.faint
                            }
                            Gauge {
                                visible: sysPanel.hasGpu
                                value: Stats.vram; label: "VRAM"
                                sub: (Stats.vramUsed / 1024).toFixed(1) + "/" + Math.round(Stats.vramTotal / 1024) + "g"
                            }
                            Gauge { visible: !sysPanel.hasGpu; value: Stats.disk; label: "DISK"; sub: "/" }
                        }
                        RowLayout {
                            visible: sysPanel.hasGpu
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 8
                            Mono { text: "disk"; color: Theme.muted }
                            HeatBar { value: Stats.disk }
                            Mono { text: Stats.disk + "%"; color: Theme.ink; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 32 }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            implicitHeight: net.implicitHeight
                            NetGraph { id: net; width: parent.width; down: Stats.netHist; up: Stats.txHist }
                            Row {
                                anchors { top: parent.top; right: parent.right }
                                spacing: 8
                                Mono { text: "↓" + Stats.rate(Stats.rx); color: Theme.blue; font.pixelSize: Theme.label }
                                Mono { text: "↑" + Stats.rate(Stats.tx); color: Theme.rose; font.pixelSize: Theme.label }
                            }
                            Mono { anchors.top: parent.top; anchors.left: parent.left; text: "net"; color: Theme.faint; font.pixelSize: Theme.label }
                        }
                    }

                    Panel {
                        id: mediaPanel
                        visible: root.showMedia
                        title: "NOW // PLAYING"
                        status: root.player?.isPlaying ? "▶ playing" : "▮▮ paused"
                        statusHue: Theme.rose
                        Mono {
                            Layout.fillWidth: true
                            text: root.player?.trackTitle ?? ""
                            color: Theme.ink; font.pixelSize: Theme.body; font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Mono {
                            Layout.fillWidth: true
                            text: root.player?.trackArtist ?? ""
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            spacing: Theme.gap
                            Repeater {
                                model: [
                                    { t: "◀◀", f: () => root.player?.previous() },
                                    { t: root.player?.isPlaying ? "▮▮" : "▶", f: () => root.player?.togglePlaying(), main: true },
                                    { t: "▶▶", f: () => root.player?.next() }
                                ]
                                Rectangle {
                                    required property var modelData
                                    implicitWidth: 36; implicitHeight: Theme.controlSm + 4
                                    radius: Theme.radius
                                    color: btn.containsMouse ? Theme.bg300 : Theme.bg200
                                    border.width: 1
                                    border.color: modelData.main ? Theme.rose : Theme.line
                                    Mono { anchors.centerIn: parent; text: parent.modelData.t; color: parent.modelData.main ? Theme.rose : Theme.ink }
                                    MouseArea { id: btn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.f() }
                                }
                            }
                        }
                    }
                }

                // ── the left column ──
                ColumnLayout {
                    id: colLeft
                    visible: win.twoCols && children.length > 0
                    Layout.preferredWidth: root.colW
                    Layout.alignment: Qt.AlignTop
                    spacing: 16

                    Panel {
                        id: wxPanel
                        visible: root.showWeather
                        title: "WX // OUTSIDE"
                        status: Feeds.weather.place ?? ""
                        statusHue: Theme.gold
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            Text {
                                Layout.preferredHeight: 52
                                verticalAlignment: Text.AlignVCenter
                                text: Feeds.weather.sym ?? ""
                                color: root.hue(Feeds.weather.hue)
                                font.pixelSize: 40
                            }
                            ColumnLayout {
                                spacing: 0
                                Text {
                                    text: (Feeds.weather.temp ?? "") + "°"
                                    color: Theme.ink
                                    font { family: Theme.font; pixelSize: 28; weight: Font.DemiBold }
                                }
                                Mono { text: Feeds.weather.desc ?? "" }
                            }
                            Item { Layout.fillWidth: true }
                            ColumnLayout {
                                spacing: 2
                                Mono { Layout.alignment: Qt.AlignRight; text: "feels " + Feeds.weather.feels + "°"; color: Theme.faint }
                                Mono { Layout.alignment: Qt.AlignRight; text: "↓" + Feeds.weather.min + "° ↑" + Feeds.weather.max + "°"; color: Theme.faint }
                                Mono { Layout.alignment: Qt.AlignRight; text: Feeds.weather.hum + "% · " + Feeds.weather.wind + "km/h"; color: Theme.faint }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 0
                            Repeater {
                                id: wxNext
                                model: Feeds.weather.next ?? []
                                // the slots span the whole panel: first flush left, last flush right
                                ColumnLayout {
                                    required property var modelData
                                    required property int index
                                    readonly property int al: index === 0 ? Qt.AlignLeft
                                        : index === wxNext.count - 1 ? Qt.AlignRight : Qt.AlignHCenter
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    // a layout's max width defaults to its content's; lift it or fillWidth does nothing
                                    Layout.maximumWidth: Number.POSITIVE_INFINITY
                                    spacing: 1
                                    Mono { Layout.alignment: parent.al; text: modelData.h + "h"; color: Theme.faint; font.pixelSize: Theme.label }
                                    // fixed height: weather glyphs come from different fallback fonts with different line heights
                                    Text {
                                        Layout.alignment: parent.al
                                        Layout.preferredHeight: 24
                                        verticalAlignment: Text.AlignVCenter
                                        text: modelData.sym; color: root.hue(modelData.hue); font.pixelSize: 18
                                    }
                                    Mono { Layout.alignment: parent.al; text: modelData.t + "°"; color: Theme.ink }
                                    Mono {
                                        Layout.alignment: parent.al
                                        text: modelData.rain + "%"
                                        color: modelData.rain >= 50 ? Theme.blue : Theme.faint
                                        font.pixelSize: Theme.label
                                    }
                                }
                            }
                        }
                    }

                    Panel {
                        id: srvPanel
                        readonly property var hosts: Feeds.srv.hosts ?? []
                        // hosts and their service checks together
                        readonly property var all: hosts.filter(h => !h.group).concat(...hosts.map(h => h.services ?? []))
                        readonly property int up: all.filter(x => x.up).length
                        visible: root.showSrv
                        title: "SRV // HOMELAB"
                        status: up + "/" + all.length + " up"
                        statusHue: up === all.length ? Theme.success : Theme.danger
                        Repeater {
                            model: srvPanel.hosts
                            ColumnLayout {
                                id: hostBlock
                                required property var modelData
                                readonly property var svcs: modelData.services ?? []
                                readonly property int svcUp: svcs.filter(x => x.up).length
                                Layout.fillWidth: true
                                spacing: 3
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.gap
                                    Mark { hollow: !!hostBlock.modelData.group; hue: hostBlock.modelData.up ? Theme.success : Theme.danger }
                                    Mono { text: hostBlock.modelData.name; color: Theme.ink; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.preferredWidth: 104 }
                                    Art {
                                        visible: !hostBlock.modelData.group
                                        text: Stats.spark((Feeds.srvHist[hostBlock.modelData.name] ?? []).map(v => Math.max(0, v)).slice(-16))
                                        color: hostBlock.modelData.up ? Theme.blue : Theme.danger
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    Mono {
                                        visible: hostBlock.svcs.length > 0
                                        text: hostBlock.svcUp + "/" + hostBlock.svcs.length
                                        color: hostBlock.svcUp === hostBlock.svcs.length ? Theme.faint : Theme.danger
                                    }
                                    Mono {
                                        visible: !hostBlock.modelData.group
                                        text: hostBlock.modelData.up
                                            ? (hostBlock.modelData.ms < 10 ? hostBlock.modelData.ms.toFixed(1) : Math.round(hostBlock.modelData.ms)) + "ms"
                                            : "down"
                                        color: hostBlock.modelData.up ? (hostBlock.modelData.ms >= 100 ? Theme.warning : Theme.muted) : Theme.danger
                                    }
                                }
                                // the host's services: a dot each, the name; hover for latency / HTTP code
                                Flow {
                                    visible: hostBlock.svcs.length > 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    Layout.bottomMargin: 3
                                    spacing: 4
                                    Repeater {
                                        model: hostBlock.svcs
                                        Rectangle {
                                            id: chip
                                            required property var modelData
                                            readonly property color hue: !modelData.up ? Theme.danger
                                                : modelData.ms >= 500 ? Theme.warning : Theme.success
                                            width: chipText.implicitWidth + 10
                                            height: chipText.implicitHeight + 4
                                            radius: Theme.radiusSm
                                            color: modelData.up ? (chipHover.containsMouse ? Theme.bg300 : Theme.bg200) : Theme.soft(Theme.danger)
                                            border.width: 1
                                            border.color: modelData.up ? Theme.alpha(chip.hue, 0.18) : Theme.danger
                                            Text {
                                                id: chipText
                                                anchors.centerIn: parent
                                                textFormat: Text.StyledText
                                                text: "<font color='" + chip.hue + "'>■</font> " + (chipHover.containsMouse
                                                    ? (chip.modelData.up ? Math.round(chip.modelData.ms) + "ms" + (chip.modelData.code ? " · " + chip.modelData.code : "") : "down")
                                                    : chip.modelData.name)
                                                color: chip.modelData.up ? Theme.muted : Theme.danger
                                                font { family: Theme.font; pixelSize: Theme.label }
                                            }
                                            MouseArea { id: chipHover; anchors.fill: parent; hoverEnabled: true }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Panel {
                        id: calPanel
                        readonly property var c: Feeds.cal
                        readonly property var events: c.events ?? []
                        readonly property real now: clock.date.getTime() / 1000
                        readonly property var first: events.length ? events[0] : null
                        visible: root.showCal
                        title: "CAL // NEXT"
                        status: !first ? "" : first.allday ? root.dayLabel(first.start) + " · all day"
                            : first.start <= now ? "now · until " + Qt.formatTime(new Date(first.end * 1000), "HH:mm")
                            : "in " + root.until(first.start - now)
                        statusHue: first && first.start <= now ? Theme.success : Theme.accent
                        Mono {
                            visible: calPanel.c.ok !== true
                            Layout.fillWidth: true
                            text: (calPanel.c.error ?? "")
                            color: Theme.danger
                            wrapMode: Text.Wrap
                        }
                        Mono {
                            visible: calPanel.c.ok === true && calPanel.events.length === 0
                            text: "nothing coming up"
                            color: Theme.faint
                        }
                        Repeater {
                            model: calPanel.events.slice(0, 6)
                            RowLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                Mono {
                                    text: root.dayLabel(modelData.start)
                                    color: index === 0 ? Theme.accent : Theme.faint
                                    Layout.preferredWidth: 40
                                }
                                Mono {
                                    text: modelData.allday ? "all day" : Qt.formatTime(new Date(modelData.start * 1000), "HH:mm")
                                    color: index === 0 ? Theme.accent : Theme.muted
                                    font.weight: index === 0 ? Font.DemiBold : Font.Normal
                                    Layout.preferredWidth: 46
                                }
                                Mono {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: Theme.ink
                                    elide: Text.ElideRight
                                }
                                Mono {
                                    Layout.maximumWidth: 90
                                    text: modelData.where
                                    color: Theme.faint
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Panel {
                        id: mensaPanel
                        readonly property var m: Feeds.mensa
                        // "2026-11-30" → that day's midnight, local time
                        readonly property real day: {
                            const p = (m.date ?? "").split("-").map(Number);
                            return p.length === 3 ? new Date(p[0], p[1] - 1, p[2]).getTime() / 1000 : 0;
                        }
                        visible: root.showMensa
                        title: "MENSA // X"
                        status: day ? root.dayLabel(day) : ""
                        statusHue: day && root.dayLabel(day) === "today" ? Theme.accent : Theme.muted
                        Mono {
                            visible: mensaPanel.m.ok !== true
                            Layout.fillWidth: true
                            text: (mensaPanel.m.error ?? "")
                            color: Theme.danger
                            wrapMode: Text.Wrap
                        }
                        Mono {
                            visible: mensaPanel.m.ok === true && (mensaPanel.m.dishes ?? []).length === 0
                            text: "no menu this week"
                            color: Theme.faint
                        }
                        Repeater {
                            model: mensaPanel.m.dishes ?? []
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                Mono {
                                    Layout.alignment: Qt.AlignTop
                                    text: modelData.kind || "·"
                                    color: root.dishHue(modelData.kind)
                                    Layout.preferredWidth: 52
                                }
                                Mono {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignTop
                                    text: modelData.name
                                    color: Theme.ink
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                Mono { Layout.alignment: Qt.AlignTop; text: modelData.price; color: Theme.muted }
                            }
                        }
                        RowLayout {
                            visible: (mensaPanel.m.soup ?? "") !== ""
                            Layout.fillWidth: true
                            spacing: 8
                            Mono { text: "suppe"; color: Theme.amber; Layout.preferredWidth: 52 }
                            Mono { Layout.fillWidth: true; text: mensaPanel.m.soup ?? ""; color: Theme.ink; elide: Text.ElideRight }
                        }
                        Mono {
                            visible: (mensaPanel.m.sides ?? []).length > 0
                            Layout.fillWidth: true
                            text: "+ " + (mensaPanel.m.sides ?? []).slice(0, 4).join(" · ")
                            color: Theme.faint
                            wrapMode: Text.Wrap
                        }
                    }

                    Panel {
                        id: procPanel
                        visible: root.showProc
                        title: "PROC // TOP"
                        status: root.armed ? "click again = kill " + root.armed : "click = kill"
                        statusHue: root.armed ? Theme.danger : Theme.faint
                        // a table: header in label style on a hairline, numbers right-aligned
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.gap
                            component Head: Mono { color: Theme.faint; font.pixelSize: Theme.label; font.weight: Font.DemiBold; font.letterSpacing: Theme.tracking; font.capitalization: Font.AllUppercase }
                            Head { text: "pid"; Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight }
                            Head { text: "name"; Layout.fillWidth: true }
                            Head { text: "cpu"; color: Theme.ink; Layout.preferredWidth: 56 + Theme.gap + 34 }
                            Head { text: "ram"; Layout.preferredWidth: 40; horizontalAlignment: Text.AlignRight }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
                        Repeater {
                            model: Feeds.procs
                            Item {
                                id: prow
                                required property var modelData
                                readonly property bool safe: root.protectedProcs.indexOf(modelData.name) >= 0
                                readonly property bool armed: root.armed === modelData.pid
                                Layout.fillWidth: true
                                implicitHeight: cells.implicitHeight + 6
                                Rectangle { anchors.fill: parent; radius: Theme.radiusSm; color: prow.armed ? Theme.soft(Theme.danger) : hover.containsMouse && !prow.safe ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
                                RowLayout {
                                  id: cells
                                  anchors.fill: parent
                                  spacing: Theme.gap
                                  Mono { text: prow.modelData.pid; color: Theme.faint; Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight }
                                  Mono {
                                      Layout.fillWidth: true
                                      text: prow.armed ? "kill " + prow.modelData.name + "?" : prow.modelData.name
                                      color: prow.armed ? Theme.danger : Theme.ink
                                      font.weight: prow.armed ? Font.DemiBold : Font.Normal
                                      elide: Text.ElideRight
                                  }
                                  MiniBar { value: Math.min(100, prow.modelData.cpu) }
                                  Mono { text: Math.round(prow.modelData.cpu) + "%"; color: Theme.muted; Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight }
                                  Mono { text: prow.modelData.mem.toFixed(1) + "%"; color: Theme.faint; Layout.preferredWidth: 40; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea {
                                    id: hover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: prow.safe ? Qt.ArrowCursor : Qt.PointingHandCursor
                                    onClicked: root.tapKill(prow.modelData.pid, prow.safe)
                                }
                            }
                        }
                    }

                    Panel {
                        id: gitPanel
                        readonly property var repos: Feeds.git.repos ?? []
                        readonly property int maxRows: 8
                        visible: root.showGit
                        title: "GIT // DIRTY"
                        status: repos.length + "/" + (Feeds.git.total ?? 0) + " dirty"
                        statusHue: repos.some(r => r.ahead > 0) ? Theme.gold : Theme.muted
                        Repeater {
                            model: gitPanel.repos.slice(0, gitPanel.maxRows)
                            Item {
                                id: grow
                                required property var modelData
                                readonly property var r: modelData
                                Layout.fillWidth: true
                                implicitHeight: gcells.implicitHeight + 2
                                Rectangle { anchors.fill: parent; radius: Theme.radiusSm; color: ghover.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
                                RowLayout {
                                    id: gcells
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 6
                                    // heat of the repo: more uncommitted work = hotter
                                    Rectangle {
                                        implicitWidth: 3; implicitHeight: 14; radius: 1
                                        color: root.heat(Math.min(1, (grow.r.changed + 2 * grow.r.ahead) / 30))
                                    }
                                    Mono { text: grow.r.name; color: Theme.ink; elide: Text.ElideRight; Layout.maximumWidth: 150 }
                                    Mono { text: grow.r.branch; color: Theme.faint; font.pixelSize: Theme.label; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Mono { visible: grow.r.changed > 0; text: "✎" + grow.r.changed; color: Theme.gold }
                                    Mono { visible: grow.r.untracked > 0; text: "+" + grow.r.untracked; color: Theme.faint }
                                    Mono { visible: grow.r.ahead > 0; text: "↑" + grow.r.ahead; color: Theme.rose }
                                    Mono { visible: grow.r.behind > 0; text: "↓" + grow.r.behind; color: Theme.blue }
                                    Mono { visible: !grow.r.remote; text: "local"; color: Theme.faint; font.pixelSize: Theme.label }
                                }
                                // click: a terminal in the repo
                                MouseArea {
                                    id: ghover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Quickshell.execDetached(["kitty", "--directory", grow.r.path])
                                }
                            }
                        }
                        Mono {
                            visible: gitPanel.repos.length > gitPanel.maxRows
                            text: "+" + (gitPanel.repos.length - gitPanel.maxRows) + " more · "
                                + gitPanel.repos.slice(gitPanel.maxRows).map(r => r.name).join(" · ")
                            color: Theme.faint
                            font.pixelSize: Theme.label
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    Panel {
                        id: todoPanel
                        readonly property var prs: Feeds.todo.prs ?? []
                        readonly property var tasks: Feeds.todo.tasks ?? []
                        readonly property int reviews: prs.filter(p => p.kind === "review").length
                        visible: root.showTodo
                        title: "TODO // NEXT"
                        status: (reviews ? reviews + " review" + (reviews > 1 ? "s" : "") + " · " : "")
                            + prs.length + " pr · " + tasks.length + " task" + (tasks.length === 1 ? "" : "s")
                        statusHue: reviews ? Theme.cyan : Theme.muted
                        Mono {
                            visible: (Feeds.todo.errors ?? []).length > 0
                            Layout.fillWidth: true
                            text: (Feeds.todo.errors ?? []).join(" · ")
                            color: Theme.danger
                            wrapMode: Text.Wrap
                        }
                        // pull requests: review requests first, then mine; click opens it
                        Repeater {
                            model: todoPanel.prs.slice(0, 6)
                            Item {
                                id: prow2
                                required property var modelData
                                readonly property var p: modelData
                                readonly property color ciHue: p.ci === "success" ? Theme.success
                                    : p.ci === "failure" || p.ci === "error" ? Theme.danger
                                    : p.ci === "pending" || p.ci === "expected" ? Theme.warning : Theme.faint
                                Layout.fillWidth: true
                                implicitHeight: prcells.implicitHeight + 2
                                Rectangle { anchors.fill: parent; radius: Theme.radiusSm; color: prhover.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
                                RowLayout {
                                    id: prcells
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 6
                                    Rectangle {
                                        implicitWidth: tag.implicitWidth + 8; implicitHeight: tag.implicitHeight + 2
                                        radius: Theme.radiusSm
                                        color: Theme.soft(prow2.p.kind === "review" ? Theme.cyan : Theme.gold)
                                        Mono {
                                            id: tag
                                            anchors.centerIn: parent
                                            text: prow2.p.kind === "review" ? "review" : prow2.p.draft ? "draft" : "pr"
                                            color: prow2.p.kind === "review" ? Theme.cyan : prow2.p.draft ? Theme.faint : Theme.gold
                                            font.pixelSize: Theme.label
                                        }
                                    }
                                    Mark { hue: prow2.ciHue; visible: prow2.p.ci !== "" }
                                    Mono {
                                        Layout.fillWidth: true
                                        text: prow2.p.title
                                        color: Theme.ink
                                        elide: Text.ElideRight
                                    }
                                    Mono {
                                        text: prow2.p.repo.split("/")[1] + "#" + prow2.p.number
                                        color: Theme.faint
                                        font.pixelSize: Theme.label
                                        Layout.maximumWidth: 130
                                        elide: Text.ElideLeft
                                    }
                                }
                                MouseArea {
                                    id: prhover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(prow2.p.url)
                                }
                            }
                        }
                        Rectangle {
                            visible: todoPanel.prs.length > 0 && todoPanel.tasks.length > 0
                            Layout.fillWidth: true
                            Layout.topMargin: 2; Layout.bottomMargin: 2
                            implicitHeight: 1
                            color: Theme.line
                        }
                        // tasks: due first, then by priority; click opens the tasks app
                        Repeater {
                            model: todoPanel.tasks.slice(0, 6)
                            Item {
                                id: trow
                                required property var modelData
                                readonly property var t: modelData
                                readonly property bool over: t.due > 0 && t.due < clock.date.getTime() / 1000
                                readonly property bool soon: root.dueSoon(t)
                                // iCalendar: 1–4 high, 5 medium, 6–9 low, 0 none
                                readonly property color prioHue: t.prio >= 1 && t.prio <= 4 ? Theme.warning
                                    : t.prio === 5 ? Theme.gold : Theme.faint
                                Layout.fillWidth: true
                                implicitHeight: tcells.implicitHeight + 2
                                Rectangle { anchors.fill: parent; radius: Theme.radiusSm; color: thover.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
                                RowLayout {
                                    id: tcells
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 6
                                    Mark { hue: trow.prioHue; hollow: true; implicitWidth: 8; implicitHeight: 8 }
                                    Mono { Layout.fillWidth: true; text: trow.t.title; color: Theme.ink; elide: Text.ElideRight }
                                    Mono {
                                        visible: trow.t.due > 0
                                        text: trow.over ? "overdue" : root.dayLabel(trow.t.due)
                                            + (trow.t.allday ? "" : " " + Qt.formatTime(new Date(trow.t.due * 1000), "HH:mm"))
                                        color: trow.over ? Theme.danger : trow.soon ? Theme.warning : Theme.muted
                                    }
                                    Mono { text: trow.t.list.toLowerCase(); color: Theme.faint; font.pixelSize: Theme.label; Layout.maximumWidth: 70; elide: Text.ElideRight }
                                }
                                MouseArea {
                                    id: thover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Feeds.todo.tasks_url ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: if (Feeds.todo.tasks_url) Qt.openUrlExternally(Feeds.todo.tasks_url)
                                }
                            }
                        }
                        Mono {
                            visible: todoPanel.tasks.length > 6
                            text: "+" + (todoPanel.tasks.length - 6) + " more tasks"
                            color: Theme.faint
                            font.pixelSize: Theme.label
                        }
                    }

                    Panel {
                        id: vulnPanel
                        readonly property var v: Feeds.vuln
                        readonly property int crit: root.vulnCount("critical", false)
                        readonly property int high: root.vulnCount("high", false)
                        readonly property int critFix: root.vulnCount("critical", true)
                        readonly property real age: v.scanned ? clock.date.getTime() / 1000 - v.scanned : 0
                        visible: root.showVuln
                        title: "VULN // HOMELAB"
                        status: v.ok !== true ? "" : crit + high === 0 ? "clean" : crit + " crit · " + high + " high"
                        statusHue: crit > 0 ? Theme.danger : high > 0 ? Theme.warning : Theme.success
                        Mono {
                            visible: vulnPanel.v.ok !== true
                            Layout.fillWidth: true
                            text: (vulnPanel.v.pending ? "··· " : "") + (vulnPanel.v.error ?? "")
                            color: vulnPanel.v.pending ? Theme.faint : Theme.danger
                            wrapMode: Text.Wrap
                        }
                        // severity strip: every critical / high CVE of all images as one bar, fixable ones bright
                        Row {
                            visible: vulnPanel.v.ok === true && vulnPanel.crit + vulnPanel.high > 0
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4
                            height: 6
                            spacing: 1
                            readonly property real total: Math.max(1, vulnPanel.crit + vulnPanel.high)
                            readonly property int highFix: root.vulnCount("high", true)
                            Repeater {
                                model: [
                                    { n: vulnPanel.critFix, c: Theme.danger, a: 1 },
                                    { n: vulnPanel.crit - vulnPanel.critFix, c: Theme.danger, a: 0.35 },
                                    { n: parent.highFix, c: Theme.warning, a: 1 },
                                    { n: vulnPanel.high - parent.highFix, c: Theme.warning, a: 0.35 }
                                ]
                                Rectangle {
                                    required property var modelData
                                    visible: modelData.n > 0
                                    width: Math.max(2, (parent.width - 3) * modelData.n / parent.total)
                                    height: 6
                                    radius: 1
                                    color: Theme.alpha(modelData.c, modelData.a)
                                }
                            }
                        }
                        Repeater {
                            model: vulnPanel.v.ok === true ? vulnPanel.v.hosts ?? [] : []
                            ColumnLayout {
                                id: vhost
                                required property var modelData
                                readonly property var h: modelData
                                readonly property var bad: (h.images ?? [])
                                    .filter(i => (i.counts?.critical ?? 0) + (i.counts?.high ?? 0) > 0 || i.update || i.error)
                                    .sort((a, b) => root.vulnRank(b) - root.vulnRank(a))
                                readonly property int updates: (h.images ?? []).filter(i => i.update).length
                                Layout.fillWidth: true
                                spacing: 2
                                RowLayout {
                                    Layout.fillWidth: true
                                    Mark { hollow: true; hue: vhost.h.error ? Theme.danger : Theme.muted }
                                    Mono { text: vhost.h.name; color: Theme.ink; font.weight: Font.DemiBold }
                                    Mono { text: (vhost.h.images ?? []).length + " img"; color: Theme.faint; font.pixelSize: Theme.label }
                                    Item { Layout.fillWidth: true }
                                    Mono {
                                        visible: vhost.updates > 0
                                        text: "↑" + vhost.updates
                                        color: Theme.cyan
                                    }
                                    Mono {
                                        visible: !!vhost.h.apt
                                        text: "apt " + (vhost.h.apt?.security ?? 0) + "s/" + (vhost.h.apt?.updates ?? 0)
                                        color: (vhost.h.apt?.security ?? 0) > 0 ? Theme.danger : Theme.faint
                                    }
                                    Mono { visible: vhost.h.apt?.reboot === true; text: "⟳"; color: Theme.gold }
                                }
                                Mono {
                                    visible: !!vhost.h.error
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    text: vhost.h.error ?? ""
                                    color: Theme.danger
                                    font.pixelSize: Theme.label
                                    elide: Text.ElideRight
                                }
                                // the worst images: hover for the worst CVE, click opens it
                                Repeater {
                                    model: vhost.bad.slice(0, 6)
                                    Item {
                                        id: vrow
                                        required property var modelData
                                        readonly property var i: modelData
                                        readonly property var w: (i.worst ?? [])[0] ?? null
                                        readonly property int c: i.counts?.critical ?? 0
                                        readonly property int hi: i.counts?.high ?? 0
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 14
                                        implicitHeight: vcells.implicitHeight + 2
                                        Rectangle { anchors.fill: parent; radius: Theme.radiusSm; color: vhover.containsMouse ? Theme.bg200 : Theme.alpha(Theme.bg200, 0) }
                                        RowLayout {
                                            id: vcells
                                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 6
                                            Rectangle {
                                                implicitWidth: 3; implicitHeight: 13; radius: 1
                                                color: vrow.i.error ? Theme.faint : root.heat(Math.min(1, root.vulnRank(vrow.i) / 1200))
                                            }
                                            Mono {
                                                Layout.fillWidth: true
                                                text: vhover.containsMouse && vrow.w
                                                    ? vrow.w.id + " · " + vrow.w.pkg + (vrow.w.fixed ? " → " + vrow.w.fixed : " (no fix)")
                                                    : vrow.i.pods.join(" ") + "  " + vrow.i.image.split("/").pop().split("@")[0]
                                                color: vhover.containsMouse ? Theme.ink : Theme.muted
                                                elide: Text.ElideRight
                                            }
                                            Mono { visible: !!vrow.i.error; text: "scan failed"; color: Theme.faint; font.pixelSize: Theme.label }
                                            Mono {
                                                visible: vrow.c > 0
                                                text: "C" + vrow.c
                                                color: (vrow.i.fixable?.critical ?? 0) > 0 ? Theme.danger : Theme.alpha(Theme.danger, 0.55)
                                                font.weight: (vrow.i.fixable?.critical ?? 0) > 0 ? Font.DemiBold : Font.Normal
                                            }
                                            Mono {
                                                visible: vrow.hi > 0
                                                text: "H" + vrow.hi
                                                color: (vrow.i.fixable?.high ?? 0) > 0 ? Theme.warning : Theme.alpha(Theme.warning, 0.55)
                                            }
                                            Mono { visible: vrow.i.update === true; text: "↑"; color: Theme.cyan }
                                        }
                                        MouseArea {
                                            id: vhover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: vrow.w?.url ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (vrow.w?.url) Qt.openUrlExternally(vrow.w.url)
                                        }
                                    }
                                }
                                Mono {
                                    visible: vhost.bad.length > 6
                                    Layout.leftMargin: 14
                                    text: "+" + (vhost.bad.length - 6) + " more"
                                    color: Theme.faint
                                    font.pixelSize: Theme.label
                                }
                            }
                        }
                        Mono {
                            visible: vulnPanel.v.ok === true
                            Layout.topMargin: 2
                            text: "scanned " + root.until(vulnPanel.age) + " ago · bright = fix available · ↑ = newer image"
                            color: vulnPanel.age > 36 * 3600 ? Theme.danger : Theme.faint
                            font.pixelSize: Theme.label
                        }
                    }
                }
            }
        }
    }
}
