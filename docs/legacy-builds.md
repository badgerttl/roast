
# Standalone menu bar apps

Open only the .app bundles you want. Each has a separate process, launch-at-login setting and Quit command. Right-click an icon for those options. Hold Command while dragging a menu bar item to reposition it. Roast is optional.

| App | Controls |
|---|---|
| Pulse | CPU and estimated memory percentages with one-minute graphs. |
| Beacon | Upload and download on en interfaces in bytes per second. Disable the five-second ping to 1.1.1.1 in the panel. A dash indicates an unavailable reading. |
| Grove | Use Add folder or star a subfolder to save it. Click a name to open Finder or the arrow to browse. Favorites are local paths. |
| Brew | Keep awake, with optional timers and app rules. See [Brew](brew.md). |
| Steep | Type 15m Tea or 4:30pm Leave. Allow notifications for reminders. Existing Roast alarms stay in Roast. |
| Scratch | Edit Markdown directly. Move to a new line to format the previous one. Copy and export preserve the Markdown source. Imports the Roast note once if available. |
| Chord | Control-Option-K opens search. Arrow keys and Return launch neighboring utilities or copy displayed key combinations. Choose another letter in the panel. Reading a running app’s menus needs Accessibility permission. |

Run `./apps.sh` to build all seven or `./apps.sh Pulse Beacon Grove` for a subset. Quit the selected apps before rebuilding. Each build targets macOS 14 or later on this Mac and uses local ad hoc signing.

# Legacy Roast dashboard

The original dashboard is available in the legacy check build. Left-click the four squares in the menu bar to bring it back. Right-click for a list of tools. Press **⌘K** and type a tool name or keyword, then press Return. The pin beside the clock floats the window. Each tool also has a separate menu bar pin.


## Set up

Choose Settings for the Evergreen, Espresso or Midnight theme, launch at login, optional Control–Option shortcuts and module switches. Shortcuts toggle the corresponding tool window. They start unassigned. The dashboard is local and runs on macOS 14 or newer.

If standalone [Brew](brew.md) is running, it keeps control of its existing session. The first time Roast can take over, it imports saved Brew preferences and rules once. Subsequent changes are independent. Manual sessions do not transfer. Option-click Roast when it controls Brew to toggle sleep prevention. The grid changes to a steaming cup while active.

## Toolkit

| Tool | How to use it |
|---|---|
| Brew | Click the large cup to start or stop, choose a timer or configure app rules. |
| Steep | Type `15m Tea` or `4:30pm Leave`. Snooze or dismiss reminders. Repeat scheduling needs Roast running. Turning the module off cancels its reminders. A linked Brew timer starts independently, rounded up to whole minutes. |
| Scratch | Write a local note, preview inline Markdown or export a .md file. |
| Shade | Hide other apps or desktop icons. Enter the name of your own Shortcuts workflow to apply a Focus or presentation setup. Desktop icon changes relaunch Finder. |
| Clockwork | Search time zone names and compare work hours. The overlap calculation uses 9 am to 5 pm every day. |
| Pulse | Watch CPU, estimated memory use, network throughput, GPU where available, storage, swap and top processes. Pin for live CPU. |
| Mixer | Change system input/output, save device pairs, select a preferred output on reconnect and toggle hardware mute on supported inputs. Device pairs match by name. |
| Switchboard | Open system preferences, Weather or Screenshot controls, toggle hidden files and clear the clipboard. Toggling hidden files restarts Finder. |
| Unplug | View battery charge, current, capacity and cycles where reported by macOS. |
| Beacon | Check link quality and recent connection changes. The latency button sends three pings to 1.1.1.1. Transfer rates aggregate en interfaces. |
| Spaces | Save visible app layouts with Accessibility permission. Matching uses app identifier and window order. An optional profile applies when a display connects. Some apps restrict sizing. Missing windows are skipped if the app has not opened in time. |
| Chord | Search system and Roast shortcuts. With Accessibility permission, read keyboard equivalents from an app's exposed menus. |
| Stash | Format JSON, convert Base64 and Unix timestamps, generate UUIDs or copy plain text. Optional text history retains up to 30 items in memory for one hour. Foreground app exclusions are best effort. Leave history off for sensitive work. |
| Palette | Sample screen colors, save swatches and copy RGB or HEX values. |
| Shelf | Drop files or folders to keep references, drag out or reveal in Finder. Removing a reference keeps the original file. |
| Dockyard | Use the installed Docker CLI and its configured context. Inspect usage and logs. Start, stop and restart require a second click. |
| Branch | Choose local repositories to see branch and working tree status. |
| Peek | Open Terminal in a folder or run a noninteractive zsh command in the dashboard. Each command gets a new shell. Roast requests termination after 15 seconds and limits displayed output to 80 KB. Only run commands you trust. |

Settings, pinned text, the note and file paths are stored locally in UserDefaults without separate encryption. Clipboard history starts off. No analytics or cloud account is required. Notifications, login items and Accessibility are managed by macOS. Local ad hoc builds may need permissions renewed after rebuilding.

## Build and verify

Run `./roast.sh` with the Swift command line tools to build and ad hoc sign Roast.app for the local architecture. Quit Roast before rebuilding. The icon can be regenerated using `swift Artwork/Icon.swift` and `iconutil -c icns .build/Roast.iconset -o Artwork/Roast.icns`.

Run `./test.sh` for the Brew session and power tests. Run `./check-roast.sh` in a logged-in desktop session to compile a separate test app, exercise the views, and capture local screenshots under .build. The check uses a temporary Git repository and reads Docker status if available. It does not change containers. The standalone Brew build remains available through `./build.sh`.

## Shared signing identity

The build scripts read MAC_SIGNING_IDENTITY or a single signing identity name or fingerprint in ~/.config/mac-apps/signing-identity. Use the same identity on both build Macs. Keep the private key in Keychain. Without configuration these local builds use ad hoc signatures. If the configured identity is unavailable, signing fails instead of falling back.
