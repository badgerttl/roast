# Brew

Open Brew.app from Finder on this Mac. Click the cup in the menu bar to open the controls. Option-click toggles Brew and right-click opens quick actions. Reopening the app from Finder also reveals the popover.

Choose a preset or enter 1–10,080 minutes under Custom duration. Starting a new timer replaces the previous manual session. Pause freezes the countdown. Stop timer leaves app rules active. Click the circular Brew button to start an indefinite session. Clicking Stop Brew stops all active requests and suppresses running rules until you resume automation or relaunch the affected apps.

Open App Rules to add a running app or browse installed apps. Expand a rule for power overrides. Advanced opens battery protection and global power settings. Brew checks the power source every ten seconds and on app changes or wake. External power includes a connected adapter even when the battery is full.

Settings also includes optional login startup, alerts, appearance and Option–Command shortcuts. macOS may ask permission when Brew first sends an alert.

## Local development

Run `./test.sh` to test session behavior and briefly acquire and release real power assertions. Quit Brew before running `./build.sh` to create an ad hoc signed app for the current CPU architecture. Requires macOS 14 or newer and Swift command line tools. This personal build is not notarized.

See [design](./design.md), [glossary](GLOSSARY.md) and the [power assertion decision](./adr/0001-native-power-assertions.md).
