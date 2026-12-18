// Ramen Sign — every colour, font and size the shell uses (the design system's tokens.json).
// Neutral greys, warm neon, a traffic light for states (green go, orange caution, red stop),
// cyan only for focus and "here". Geist for every word you read, JetBrains Mono only for ASCII art.
pragma Singleton
import Quickshell
import QtQuick

Singleton {
    // neutral ground
    readonly property color bg000: "#060606"     // the wallpaper, full-screen overlays
    readonly property color bg100: "#0d0d0d"     // panels, cards, the bar
    readonly property color bg200: "#141414"     // fields, hover
    readonly property color bg300: "#202020"     // tracks, raised parts
    readonly property color dots:  "#1e1e1e"     // the wallpaper's dot grid
    readonly property color line:  "#343434"     // hairlines; never the only sign of a control
    readonly property color ink:   "#f2f2f2"     // content (18:1 on bg100)
    readonly property color muted: "#a8a8a8"     // secondary (8.2:1)
    readonly property color faint: "#7f7f7f"     // labels, placeholders, help (4.9:1)
    readonly property color dim:   "#626262"     // marks that are not text (3.2:1)
    readonly property color inkOnAccent: "#0d0d0d"  // text on a solid green, orange or red

    // ten neons
    readonly property color rose:   "#ff7a5c"   // media
    readonly property color red:    "#ff6458"   // stop, and the brand on the chrome; time
    readonly property color orange: "#ff9a3c"   // caution; security
    readonly property color gold:   "#ffc247"   // files / places
    readonly property color aqua:   "#4fd8cf"   // dev / shell
    readonly property color cyan:   "#45c8e6"   // FOCUS + comms
    readonly property color blue:   "#62a5ff"   // network (icons and graphs, not controls)
    readonly property color amber:  "#ffb14a"   // system
    readonly property color cream:  "#ffd98f"   // session
    readonly property color green:  "#5be37d"   // go

    // roles: use these for meaning, the hues above for categories
    readonly property color success: green      // go: accept, on, up, done
    readonly property color warning: orange     // caution: low, armed, high load
    readonly property color danger:  red        // stop: errors, destructive, down (always with a word)
    readonly property color focus:   cyan       // focus ring, current item, open panel, caret
    readonly property color accent:  red        // the brand: λ nook, ⏻, the clock, the window border

    // fire → ice, for big ASCII rows
    readonly property var rainbow: [rose, red, orange, gold, aqua, cyan, blue, amber, cream]
    // heat ramp for meters and gauges: green → gold → orange → red
    function heat(v) { return v >= 0.9 ? red : v >= 0.75 ? orange : v >= 0.5 ? gold : green }

    function soft(c) { return Qt.rgba(c.r, c.g, c.b, 0.16) }      // <hue>-soft
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    readonly property string font: "Geist"            // the interface
    readonly property string mono: "JetBrains Mono"   // ASCII art, sparklines, terminals

    // type scale (px): label is uppercase with 0.8px tracking
    readonly property int label:   11
    readonly property int small:   12
    readonly property int body:    13
    readonly property int title:   15
    readonly property int display: 22
    readonly property int hero:    32
    readonly property real tracking: 0.8

    // spacing on a 4px grid
    readonly property int hair: 2
    readonly property int edge: 4      // space-1: windows to the screen edges and the bar
    readonly property int gap:  8      // space-2: between bar items, inside rows
    readonly property int pad:  12     // space-3: card padding
    readonly property int space4: 16   // between panels
    readonly property int space6: 24   // dot-grid pitch

    // shape
    readonly property int radiusSm: 2  // keys, checkboxes, status squares, segments
    readonly property int radius:   4  // buttons, fields, rows, bar items, cards = Hyprland rounding
    readonly property int radiusLg: 8  // big overlays

    // size
    readonly property int bar:       28   // the bar: a strip flush on the bottom edge
    readonly property int pill:      22   // bar items inside the strip, 3px clear above and below
    readonly property int control:   28   // buttons, list items, option rows
    readonly property int controlSm: 20   // small buttons, keys
    readonly property int field:     32   // text fields
    readonly property int track:     8    // slider track
    readonly property int thumb:     18   // slider thumb
    readonly property int switchW:   34   // switch track 34 × 18
    readonly property int icon:      16   // icons in controls
    readonly property int status:    6    // status squares (squares, never dots)
    readonly property int focusRing: 2    // the cyan ring, always 2px

    // opacity steps
    readonly property real glass: 0.85    // panels over the wallpaper
    readonly property real solid: 0.94    // overlays over windows

    // motion
    readonly property int fast: 120       // colour, border, glow
    readonly property int move: 180       // size, position
}
