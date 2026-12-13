# λ nook v2

A Hyprland desktop in any palette, one script.

- **tile**: Hyprland 0.57 + Quickshell. A neon tiling desktop with a hack-menu launcher, a control
  center, the cheatsheet on the wallpaper and gaming tweaks. See [tile/README.md](tile/README.md).
- **shell**: zsh, the prompt (nook theme or starship) and the command-line tools (zoxide, eza, bat,
  delta, fd, ripgrep, fzf, fastfetch, btop, cava, git colours, yazi, lazygit, tldr, direnv, dust,
  duf, glow, opencode). Each one is optional.
- **wled**: WLED LED strips. Every palette becomes a WLED custom palette and a glow preset
  `nook · <palette>` (Noise 3 through network → comms → files → time), and the strips glow in that palette (devices in `config/wled.conf`).
- **login**: the login screen. The nook greeter for SDDM, or palette, cursor and wallpaper for
  Plasma Login.

Every part takes every **palette** (`palettes/*.json`):

| palette | look |
| --- | --- |
| **cocoa** | Warm espresso-brown surfaces, cream text, nine pastels. |
| **ramen** | Ramen Sign: a late-night noodle shop. Neutral black and greys, nine neons, cyan focus, red accent. |
| **haver** | Haver Night: Haver & Boecker after hours. Deep navy grounds, neon lime and engineering blue in several brightnesses, red only for danger. |

nook-tile is a session next to your desktop's own (Plasma, GNOME …), which nook leaves alone; pick
one on the login screen and it remembers your choice. The KDE Plasma rice nook used to ship lives on
in the [`stale/plasma`](https://github.com/nookware/nook/tree/stale/plasma) branch and is no longer maintained.
Tested on Nobara 44 (Plasma 6.7, Hyprland 0.57.1, NVIDIA, two monitors with one portrait).

```bash
git clone https://github.com/nookware/nook.git && cd nook
./nook                      # the TUI: pick parts, palettes and shell tools, with live previews
```

`./nook` opens a menu (fzf):

- `space` turns a part on or off.
- `⏎` opens its options. For **tile**: the palette, every piece on its own (bar and launcher,
  lock screen, look, terminal, notifications, tools, browser tabs, session fixes) and every
  package on its own, each with what it is for and whether it is installed already. For the shell: which tools and which prompt.
- **palette** sets one palette for every part.
- The pane on the right previews whatever is highlighted: the palette's colours, a bar, a
  prompt and icons, a mock-up of the desktop, what a shell tool does.
- `▶ install` shows the plan and asks before it runs anything. When it's done it offers the setup.
- **setup** (`./nook setup`) walks you through what nook can't guess, one question at a time,
  and every step can be skipped (`s`) or run alone later (`./nook setup screens`):
  - `screens`: order left to right, resolution and refresh rate, which way up, scale. Written to
    `~/.config/hypr/machine.lua` as one setup per desk: each screen is matched by its description
    (make, model, serial), not its port, and a run only replaces the rules of the screens plugged in
    now. So run it once at every desk; the laptop alone, at home and at work then each come up right,
    whatever port the dock hands out. A screen in two setups (the laptop panel) keeps one rule, the
    latest run's, and setup says so.
  - `keyboard`: the layouts (checked against the system's xkb list).
  - `widgets`: weather place, homelab hosts, the CalDAV calendar and its password in the keyring.
  - `shell`: zsh as your login shell.
  - `browser`: the default browser, and loading the nook tabs extension.
  - `session`: Hyprland preselected on the login screen.
  - `wled`: finds WLED controllers on your network and adds them to `config/wled.conf`.

  Before a file changes you see the difference and confirm it, and the old one is backed up to
  `~/.local/state/nook/`.

Your choices are remembered for next time. The package list with each distro's names (tile and every shell tool) is
`lib/packages.tsv`.

Without the TUI:

```bash
./nook install --tile --shell --login --palette=ramen               # everything in Ramen Sign
./nook install --tile --tile-palette=cocoa --no-deps                # nook-tile in cocoa, no sudo
./nook install --shell=zsh,omz,prompt-starship,zoxide,eza,bat       # just these shell parts
./nook install --tile-parts=hypr,shell,lock --packages=hyprland,quickshell,hyprlock   # exactly these
./nook setup screens keyboard   # only these setup steps
./nook palette cocoa         # switch every installed part to cocoa
./nook uninstall             # login theme and LibreWolf's look removed
```

- `--no-deps` skips packages and the login screen, so nothing runs with sudo. It lists the picked packages that are missing (satty, the screenshot editor, for example), so you can add them later.
- nook-tile needs Fedora/Nobara 44+ or Ubuntu 26.04+ (Hyprland ≥ 0.57 from COPR / PPA).

## Layout

```
nook                    the one entry point: TUI + command line
palettes/               cocoa.json, ramen.json: roles (grounds, text, focus, accent, one hue per
                        category) + 16 terminal colours; kde/ holds each palette's KDE colour scheme
tile/                   Hyprland + Quickshell (see tile/README.md)
shared/
  shell/                install.sh, zshrc, bashrc, tools.sh, the nook zsh theme, starship.toml
  cli/                  bat, btop, cava, git/delta, ripgrep, fastfetch themes
  icons/                build.sh <palette>, icons.py, appicons.py, svg/ (the rice's own icons)
  cursors/              pixelcursors.py (Nook-Pixel)
  login/                login.sh (SDDM / Plasma Login), the SDDM theme, the login wallpaper
  wled/                 wled.py: palettes + glow presets on WLED devices (--scan, --dry-run, --remove)
lib/                    lib.sh, recolor.py (any palette → any palette), preview.py (the TUI's previews)
config/                 apps.conf (the launcher's pinned apps), wled.conf
```

**How palettes work.** Every file is drawn in one palette: nook-tile and the login in ramen. `lib/recolor.py` maps it to any other palette through the roles, so focus
stays focus and "files" stays "files". It handles `#rrggbb`, `#rrggbbaa`, `#aarrggbb`, `r,g,b`,
`38;2;r;g;b` and hyprlang's `rgb()`. To add a palette, drop a `palettes/<name>.json` with the
same roles next to the two others; the TUI lists it.

## LibreWolf

`shared/browser/librewolf`: the nook look for LibreWolf 160+ (Flatpak or native) as `userChrome.css`, `userContent.css` and prefs. Navy on the wallpaper's dot grid, JetBrains Mono, a `λ ~/ >` prompt in the url bar, toolbar buttons with a focus bar on hover, vertical tabs under `TABS // OPEN` numbered `[01] [02] …` that fold to icons and open on hover, popups with a focus ring, and the new tab and settings pages in the palette. It also keeps your sign-ins when LibreWolf closes (LibreWolf's default deletes cookies and site data on every close; the cache is still cleared). The start page (new windows, `Alt+Home`) is `keys.html`, a cheatsheet of LibreWolf's keys for browsing without a mouse (tabs, url bar, find and follow links, page, window, video). Drawn in haver and recoloured on install. `./nook setup browser` offers it when LibreWolf is the default browser, `./nook palette` recolours it, `shared/browser/librewolf.sh --remove` takes it off. Its prefs sit between `// >>> nook` and `// <<< nook` in `user.js`; the rest of that file stays. Restart LibreWolf to see a change.

## Pinned apps

`config/apps.conf` lists the launcher's pinned apps. Each line has a label, a category colour and
the `.desktop` ids to try, so one line covers the native, Flatpak and Snap builds of an app. If a
pinned app isn't installed, its slot goes to the first installed app from the `[fill]` list below it.
