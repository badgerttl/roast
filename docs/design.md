# Brew

## Agreed experience

Brew is a native macOS menu bar app for personal use. Clicking the coffee cup opens a styled SwiftUI popover. Brew has no Dock icon and offers optional launch at login.

An empty monochrome cup indicates inactivity. A steaming cup indicates activity. While a timer runs, the menu bar can show the remaining time beside the cup. The circular Brew button starts and stops Brew and shows the countdown and end time.

Users can start an indefinite session, set a timer or select apps that keep the Mac awake while running, even when hidden or minimized. Timer presets are 15 minutes, 30 minutes, 1 hour, 2 hours and 4 hours. A custom picker accepts other durations.

## Initial settings

| Control | Default | Location |
| --- | --- | --- |
| Prevent idle system sleep | On | Main |
| Keep Display On | Off | Main |
| Prevent disk sleep | Off | Advanced |
| Prevent system sleep on AC power | Off | Advanced |
| Wake display on activation | Off | Advanced |

## Sessions and automation

Show every active reason in the popover. When a timer expires, any remaining reason keeps Brew active. Turning Brew off manually suppresses currently active app rules until each affected app quits and reopens or the user selects Resume Automation. Each app can inherit global settings or override them.

Timers support pause, resume, stop, adding 5 or 15 minutes and custom adjustments. On quit or restart, discard manual sessions and retain preferences and app rules. Reevaluate running apps at launch.

## Battery protection

Default to pausing below 20% on battery. Users can change the threshold, allow Brew regardless of power source or restrict it to charging.

## Notifications and shortcuts

Offer independent notification preferences. Enable timer completion and battery protection alerts by default. Disable rule activation, rule deactivation and five-minute warnings by default.

Provide configurable global shortcuts to toggle Brew, start a favorite timer and open the popover. Leave all unassigned initially.

## Appearance

Use a coffeehouse palette with evergreen, mint and cream, frosted glass, subtle steam animation and a circular countdown. Retain native macOS controls and typography.

## Timing and conflicts

Timers expire at a wall-clock deadline, even during sleep or battery protection. Explicit pause freezes the remaining duration. When power returns, resume eligible requests. Combine all requested protections until the last reason requesting each one ends.

## Controls

Left-click opens the popover, right-click opens quick actions, Option-click toggles Brew and hover shows status and remaining time. Add apps from a searchable list of running apps or browse installed apps. Show icons, names, enable switches and overrides.

The settings window groups appearance, launch at login, menu countdown and favorite timer under General. Automation manages rules. Power manages battery and advanced settings. Shortcuts & Notifications manages global shortcuts and individual alerts.

Use SwiftUI and AppKit with NSStatusItem, NSWorkspace and UserDefaults. No third-party dependencies.
