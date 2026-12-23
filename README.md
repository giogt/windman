# Windman

A small macOS background daemon for keyboard-driven window management.

Deliberately narrow and zero-dependency, it includes functionality such as
switching between apps, and moving and resizing windows.

- Global shortcuts use Carbon `RegisterEventHotKey`; **Input Monitoring is not required**.
- **Window-control permission** is required only for window actions; app switching works without it. On macOS 27.3+ this is **System & App Protection Override**; on earlier macOS it is **Accessibility** (named **Device Control and Data Access** on 27.0–27.2).
- Runs as an accessory app: no Dock icon, menu bar item, main window, or preferences window.
- No third-party packages, scripting engine, network code, IPC listener, or event tap.
- Errors are values: core code returns `Result<Success, TypedError>` and short-circuits with `flatMap`; only the daemon boundary logs failures.

## Requirements

- macOS 14 or later.
- Apple Command Line Tools with `swift`, `codesign`, `plutil`, `launchctl`, and `tccutil`.
- `just` (the command runner). It is the single entry point for building, testing,
  signing, running, installing, and managing the background service.
- Version control uses `jj` (Jujutsu); do not use `git`.

## Default shortcuts

Built-in bindings (`Opt` = Option/Alt):

| Shortcut | Action |
|---|---|
| `Opt + J/K/L/;/U/I` | Focus or launch Rex, Brave, Zed, Messages, Proton Mail, Calendar |
| `Ctrl + Opt + Cmd + ←/→/↑/↓` | Move the focused window by 50×35 points |
| `Ctrl + Opt + ←/→/↑/↓` | Snap the focused window to that screen edge (5pt margin) |
| `Opt + M` | Maximize the focused window, or restore its saved frame |
| `Opt + C` | Center the focused window keeping its size |
| `Opt + S` | Apply the frontmost app's default geometry (see below) |

## Configuration

`~/.config/windman/config.toml` (`$XDG_CONFIG_HOME` is honoured; override with
`windman --config <path>`). `just install` seeds it from `config.example.toml`
if it does not exist yet. If the file is missing, Windman uses built-in
defaults equivalent to the example; if it is invalid, Windman logs the specific
error and falls back to those defaults. Restart the daemon (`just restart`)
after editing — there is no file watcher.

```toml
[[bindings]]
combo = "alt+j"
action = "focus_app"
bundle_id = "dev.zed.Zed"

[[bindings]]
combo = "ctrl+alt+cmd+Left"
action = "move_left"            # move_*, snap_*, toggle_maximize,
                                 # center_window, apply_default_geometry

[move]                          # step_x / step_y in points (defaults 50 / 35)
step_x = 50
step_y = 35

[snap]                          # edge margins in points (default 5)
margin_x = 5
margin_y = 5

[default_geometry]              # top_margin default 12, vertical_shift default -5
top_margin = 12
vertical_shift = -5

[apps."com.google.Chrome"]      # fixed dimensions, centred; offsets optional
width = 2100
height = 1325
```

Sections present in the file override the built-in defaults: `[[bindings]]`
replaces all bindings, any `[apps."…"]` table replaces the whole app map, and
scalar settings override individually. Combos are `mod+mod+key` with modifiers
`ctrl`, `alt`/`opt`, `cmd`, `shift` and keys including letters, digits,
punctuation, arrows, F1–F12, space, tab, return, escape and delete.
Find an app's bundle ID with:

```sh
mdls -name kMDItemCFBundleIdentifier -raw /Applications/Safari.app
```

### Apply default geometry

`apply_default_geometry` centres a window of the configured fixed dimensions
on the window's own screen, applies the `vertical_shift`, clamps it inside
the screen below the menu bar (`top_margin`), pins screen-tall windows to
the top, and finally adds the per-app `offset_x`/`offset_y`. An app with no
`[apps.…]` entry keeps its current size and is simply centred.

## Recipes at a glance

Run `just` with no arguments to list the recipes.

| Recipe | Builds/signs? | What it does |
|---|---|---|
| `just test` | Tests only | Run the Swift test suite. |
| `just check` | Yes | Run tests, then build, sign, and verify the development app. |
| `just build` | Unsigned | Build a release binary and assemble `build/Windman.app`. |
| `just sign` | Yes | Build, ad-hoc sign, and verify `build/Windman.app`. |
| `just run` | Yes | Build and sign, then run `build/Windman.app` in the foreground. |
| `just install` | Yes | Build and sign, copy to `~/Applications/Windman.app`, seed the example config if absent, write the LaunchAgent, and start it in the background. |
| `just start` | No | Load the installed LaunchAgent if it is not already loaded. |
| `just restart` | No | Reload the installed LaunchAgent without rebuilding or re-signing. |
| `just stop` | No | Unload and disable the installed LaunchAgent; installed files stay. |
| `just status` | No | Show installed paths, signature validity, and service state. |
| `just logs` | No | Follow the installed LaunchAgent's stdout and stderr logs. |
| `just uninstall` | No | Stop the service and remove the installed app, LaunchAgent, and logs. |
| `just clean` | No | Remove `.build/` and `build/`; installed files are untouched. |

Set `WINDMAN_INSTALL_DIR` to use a different absolute application directory
with `just install`, `just status`, and `just uninstall`.

## Window-control permission

On **macOS 27.3+**, open **System Settings > Privacy & Security > System & App
Protection Override**, click **+**, select the copy you are running
(`build/Windman.app` for `just run`, `~/Applications/Windman.app` for
`just install`), and choose **Override System Protections**; then restart
Windman. On earlier macOS, grant **Accessibility** (or **Device Control and
Data Access** on 27.0–27.2) and restart. The startup log reports whether the
permission is fully granted, granted for selected apps only, or missing; the
daemon keeps running without it — app switching still works.

## Install and run as a LaunchAgent

```sh
just install   # build, sign, copy, seed config, write + load LaunchAgent
just status
just logs
just stop      # unload and disable; files stay
just start     # load again
just restart   # reload after changing config or granting permission
just uninstall # remove everything `just install` created
```

Installing creates `~/Library/LaunchAgents/com.local.windman.plist` running
`~/Applications/Windman.app/Contents/MacOS/windman` at login and on exit, with
logs at `~/Library/Logs/windman/windman.{out,err}.log`.

To try changes in the foreground instead:

```sh
just test
just run       # Ctrl-C stops it; refuses to run while the LaunchAgent is loaded
```

Ad-hoc signing can change the app identity between builds, so you may need to
re-grant window-control permission after `just install`. A stable identity
avoids that: `CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" just install`.

## Window behaviour and limitations

- **Maximize** fills the focused window's screen `visibleFrame` without
  entering full-screen Spaces; pressing it again restores the saved frame
  (keyed by `CGWindowID`, only while the window is still at its maximised frame).
- Frames are written **position → size → position** so the final position
  corrects clamping during resize, then read back and checked within a
  2-point tolerance. For Chromium/Electron apps `AXEnhancedUserInterface` is
  temporarily turned off during the write.
- Move/snap/centre/default operate on the frontmost app's focused window and
  its own screen. Minimised or full-screen windows may refuse frame changes;
  the failure is logged.
- The config TOML parser is a deliberately small subset (strings, integers,
  tables, arrays of tables); unsupported TOML features are reported with a
  line number rather than silently misread.
- The daemon has no UI. Diagnostics go to stderr; the LaunchAgent writes them
  to `~/Library/Logs/windman/windman.err.log`.
