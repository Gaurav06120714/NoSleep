# NoSleep

A lightweight macOS menu bar app that prevents your Mac from sleeping with a single toggle. No Dock icon, no fuss.

## What it does

NoSleep sits in your menu bar and uses macOS's `IOPMAssertion` API (the same mechanism used by Caffeine and Amphetamine) to hold a system wake assertion. While active:

- **Prevent Display Sleep** mode — keeps the display and system fully awake (default)
- **Prevent System Sleep Only** mode — allows the display to dim/sleep but keeps the CPU and network active

You can also set a **timed session** (30 min / 1 hr / 2 hr / 4 hr) that automatically releases the assertion when the time is up. Remaining time is shown in the menu bar (`☀ 45m`).

## Requirements

- macOS 13 Ventura or later
- No special permissions required — `IOPMAssertion` is available to all apps

## Build & Run

```bash
cd ~/Desktop/MyProjects/NoSleep
swift build -c release
.build/release/NoSleep
```

Or run in debug mode during development:

```bash
swift run
```

The app appears only in the menu bar (no Dock icon).

## Auto-start at Login

### Option A — Built-in toggle (recommended)

Open the menu bar app → **Launch at Login**. This uses `SMAppService` (available macOS 13+) to register the app as a login item.

### Option B — launchd plist (manual)

Create `~/Library/LaunchAgents/com.nosleep.app.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.nosleep.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>/path/to/.build/release/NoSleep</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
```

Then load it:

```bash
launchctl load ~/Library/LaunchAgents/com.nosleep.app.plist
```

## How IOPMAssertion works

`IOPMAssertion` is a reference-counted kernel-level token. When your process holds a valid assertion:

- `kIOPMAssertionTypeNoDisplaySleep` — the display idle timer and system idle sleep are both suppressed
- `kIOPMAssertionTypeNoSystemSleep` — system sleep is suppressed but the display can still sleep independently

Releasing the assertion (or process exit) immediately allows normal sleep behaviour to resume. NoSleep also releases the assertion on `deinit` as a safety net, so it can never accidentally keep the system awake after quit.

## Project structure

```
NoSleep/
  Package.swift
  NoSleep/
    Sources/
      App/           — @main entry point + NSApplicationDelegate
      MenuBar/       — NSStatusItem, menu, timed countdown
      Core/          — IOPMAssertion wrapper (SleepPreventer)
      Utilities/     — SMAppService launch-at-login helper
    Resources/
      Info.plist
```

## License

MIT — do whatever you want with it.
