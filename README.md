<img src="Artwork/Roast.png" width="104" alt="Gold coffee bean on deep green">

# Roast

Roast is a native macOS menu bar app for quick notes, reminders, keep-awake controls, favorite folders, keyboard shortcuts, and live system and network monitoring.

Click the coffee bean to open Roast. Each tool has its own detail view, and Scratch can also float above other windows.

| Tool | What you can do |
| --- | --- |
| **Brew** | Keep your Mac awake manually, for a set time, or while selected apps are open. |
| **Steep** | Set named reminders, choose a chime, and see the next countdown beside the bean. |
| **Scratch** | Write Markdown notes, highlight code, browse clipboard history, and convert text locally. |
| **Stash** | Pin favorite folders, browse subfolders, and open files without starting in Finder. |
| **Press** | Search keyboard shortcuts for macOS, Roast, and the active app. |
| **Pulse** | See CPU, memory, and disk activity by process. |
| **Beacon** | Track network speeds, latency, per-process traffic, and local TCP listeners. |

## Get started

Roast requires macOS 14 or later. Universal builds support Apple silicon and Intel Macs.

For a **notarized release**, download the universal release ZIP from the repository’s Releases page, unzip it and drag Roast.app into Applications. Open Roast and click the bean in the menu bar. Right-click the bean for shortcuts, audio devices and Launch at Login.

**Preview builds** are ad hoc signed. macOS may block a downloaded preview. To try the app before a notarized release is available, build from source on your Mac with the Xcode Command Line Tools installed. In the project directory run

```sh
./roast.sh
open Roast.app
```

Quit any previous copy before rebuilding. The local build uses the configured signing identity or falls back to ad hoc signing. See [Build and distribution](docs/distribution.md) for packaging, testing and signing.

## Quick controls

- Click a folder in Stash to open it in Finder. Use the arrow to browse inside Roast. Drag favorites to reorder them, and enable Show Files to include files.

- Control–Option–R opens Roast. Right-click the bean and choose Keyboard Shortcuts to assign Control–Option letters for each tool. Hover over a tool to see its shortcut. Right-click the bean to change the key, show or hide Brew, or switch the default audio input and output.
- Control–Option–K opens Press. With Accessibility access, it reads keyboard equivalents from the last active app’s menus when you open it. The App menus selector lets you choose another running app.
- Open the speaker menu in Steep to select or preview a sound, or mute reminders. Glass is the default. Keep Roast running for the chime. System notifications are silent to avoid playing the sound twice.
- In Steep, choose Custom and scroll the hours, minutes and seconds columns or click the adjacent values. Enter an optional name and press Set reminder. You can still type a duration or time directly.
- Pulse shows process CPU (100% per core), memory footprint and disk read/write rates. Beacon filters graphs, process traffic and local TCP listeners by adapter. All interfaces marks shared listeners. Selected-adapter rates use connections macOS attributes to that adapter across consecutive samples, so short-lived connections may be missed. Click a column to sort, click again to reverse, and hover for the full available name and PID. A dash means no rate yet and a dot means zero. Process polling runs only while the detail view is open.
- Press ⌃⌥F to show or close Floating Scratch. Change it under Keyboard Shortcuts in the bean’s right-click menu. Enable Show Scratch in Menu Bar there for a pencil icon. Right-click the pencil to choose a tab.
- Use + to create a note, the text-field icon to rename it, and the picker to switch. Type the title inline. Return or clicking away saves, and Escape cancels. The trash button asks for confirmation before permanently deleting the selected note. Deleting the last note opens a blank one. Both editors share the selected note. The original note starts as Scratch.
- Use the pop-out arrow in the Scratch header to open Note, Clipboard and Tools in a resizable window. Both windows share the note and clipboard history. Tool inputs stay separate and clear on leaving Tools. Click the pin in its title bar to toggle always-on-top. Scratch remembers the window frame and pin state. Switch to Roast with Command-Tab while the note window is open. Command-W closes it and returns Roast to menu bar mode.
- Scratch → Note highlights fenced Markdown blocks tagged with Swift, Python, JavaScript, TypeScript, Bash, PowerShell, SQL, YAML, JSON, HTML or XML. Common short tags such as py, js, ts, sh, ps1 and yml work too. Untagged blocks use best-effort detection. Explicit tags override detection. Use text to disable coloring. Copy extracts the code without its fences.
- Scratch → Tools converts Base64 (with a URL-safe switch), Base32, URL components, HTML entities, Unicode escapes, hex, JSON and Unix timestamps, computes SHA-256 and SHA-512 hashes of UTF-8 text, generates UUIDs and decodes JWTs locally. Use RS256 or ES256 with a trusted PEM public key, or HS256, HS384 or HS512 with a literal UTF-8 shared secret. The masked field clears on close or algorithm change. Expiration, issuer and audience are unchecked. Turn off Clipboard history before copying sensitive input.
- Scratch → Clipboard can keep the last 30 distinct short text copies in memory for this session. It starts off and clears on disable or quit. Sensitive text can still be captured.
- Hover over an activity graph to see a sample. Beacon’s Traffic picker selects a single en adapter or their aggregate. Latency uses the default route.

## Data and permissions

- Scratch notes, favorite folder paths, reminders and preferences live in local user defaults. Notes are stored as plain text. Clipboard history is optional, in memory only, and can contain sensitive data.
- Conversions and JWT checks run locally. Tools input is temporary. Turning off Clipboard history before copying sensitive content prevents it from being collected independently of Tools.
- Press uses optional Accessibility access to read shortcuts from the active app’s menus. System shortcuts work without it.
- Steep can request notification permission. Leave Roast running for its persistent alerts and chimes.
- Beacon uses local process and network counters. The optional latency check sends a ping to 1.1.1.1 every five seconds. Turn it off inside Beacon.
- Brew can keep your Mac awake. Use the cup to toggle it and the arrow for timers and app rules.

## Project layout

The combined app starts in `Center/main.swift`. The folders `Sources`, `Individual` and `Roast` contain shared components. Older standalone and dashboard builds are documented in [legacy builds](docs/legacy-builds.md). The supported combined build is `./roast.sh`.

## License

Roast is available under the [MIT License](LICENSE).
