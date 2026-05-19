import AppKit
import Foundation

/// Duration options for timed sleep prevention.
enum SleepDuration {
    case indefinite
    case minutes(Int)

    var label: String {
        switch self {
        case .indefinite: return "Indefinite"
        case .minutes(let m) where m < 60: return "\(m) min"
        case .minutes(let m): return "\(m / 60) hr"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .indefinite: return nil
        case .minutes(let m): return TimeInterval(m * 60)
        }
    }
}

/// Manages the NSStatusItem, menu construction, and timed-session logic.
@MainActor
final class MenuBarManager: NSObject {

    // MARK: - State

    private var statusItem: NSStatusItem?
    private let sleepPreventer = SleepPreventer()
    private var selectedDuration: SleepDuration = .indefinite
    private var timerEndDate: Date?
    private var countdownTimer: Timer?
    private var timedWorkItem: DispatchWorkItem?

    // MARK: - Setup / Teardown

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusItemAppearance()
        buildMenu()
    }

    func teardown() {
        cancelTimer()
        sleepPreventer.disable()
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
        }
        statusItem = nil
    }

    // MARK: - Toggle

    private func toggle() {
        if sleepPreventer.isActive {
            cancelTimer()
            sleepPreventer.disable()
        } else {
            sleepPreventer.enable()
            startTimer(for: selectedDuration)
        }
        updateStatusItemAppearance()
        buildMenu()
    }

    // MARK: - Timer management

    private func startTimer(for duration: SleepDuration) {
        guard let seconds = duration.seconds else { return }
        timerEndDate = Date().addingTimeInterval(seconds)

        // Auto-disable after duration
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelTimer()
                self?.sleepPreventer.disable()
                self?.updateStatusItemAppearance()
                self?.buildMenu()
            }
        }
        timedWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: workItem)

        // Countdown display — fires every 30 seconds to keep UI fresh
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateStatusItemAppearance()
            }
        }
    }

    private func cancelTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        timedWorkItem?.cancel()
        timedWorkItem = nil
        timerEndDate = nil
    }

    // MARK: - Appearance

    private func updateStatusItemAppearance() {
        guard let button = statusItem?.button else { return }

        if sleepPreventer.isActive {
            let image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "NoSleep active")
            if let image {
                // Yellow tint — not a template so the colour shows
                image.isTemplate = false
                let tinted = tintedImage(image, color: .systemYellow)
                button.image = tinted
            } else {
                button.image = nil
            }

            // Show remaining time if timed session
            if let endDate = timerEndDate {
                let remaining = max(0, endDate.timeIntervalSinceNow)
                let minutes = Int(remaining / 60)
                button.title = minutes > 0 ? " \(minutes)m" : " <1m"
            } else {
                button.title = ""
            }
        } else {
            let image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "NoSleep inactive")
            if let image {
                image.isTemplate = true
                button.image = image
            } else {
                button.image = nil
                button.title = "ZZ"
            }
            button.title = ""
        }
    }

    private func tintedImage(_ source: NSImage, color: NSColor) -> NSImage {
        let size = source.size
        let tinted = NSImage(size: size)
        tinted.lockFocus()
        source.draw(in: NSRect(origin: .zero, size: size))
        color.withAlphaComponent(1).set()
        NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
        tinted.unlockFocus()
        return tinted
    }

    // MARK: - Menu construction

    private func buildMenu() {
        let menu = NSMenu()

        // Toggle item
        let toggleTitle = sleepPreventer.isActive ? "Disable NoSleep" : "Enable NoSleep"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(toggleSleep), keyEquivalent: "")
        toggleItem.target = self
        if sleepPreventer.isActive {
            toggleItem.state = .on
        }
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        // Mode submenu
        let modeItem = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
        let modeMenu = NSMenu()

        let displayItem = NSMenuItem(title: "Prevent Display Sleep", action: #selector(setModeDisplaySleep), keyEquivalent: "")
        displayItem.target = self
        displayItem.state = (sleepPreventer.mode == .preventDisplaySleep) ? .on : .off
        modeMenu.addItem(displayItem)

        let systemItem = NSMenuItem(title: "Prevent System Sleep Only", action: #selector(setModeSystemSleep), keyEquivalent: "")
        systemItem.target = self
        systemItem.state = (sleepPreventer.mode == .preventSystemSleepOnly) ? .on : .off
        modeMenu.addItem(systemItem)

        modeItem.submenu = modeMenu
        menu.addItem(modeItem)

        // Duration submenu
        let durationItem = NSMenuItem(title: "Duration", action: nil, keyEquivalent: "")
        let durationMenu = NSMenu()
        let durations: [SleepDuration] = [.indefinite, .minutes(30), .minutes(60), .minutes(120), .minutes(240)]
        for dur in durations {
            let item = DurationMenuItem(duration: dur)
            item.title = dur.label
            item.action = #selector(setDuration(_:))
            item.target = self
            item.state = isSameDuration(dur, selectedDuration) ? .on : .off
            durationMenu.addItem(item)
        }
        durationItem.submenu = durationMenu
        menu.addItem(durationItem)

        menu.addItem(.separator())

        // Launch at Login
        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(loginItem)

        // About
        let aboutItem = NSMenuItem(title: "About NoSleep", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        // Quit
        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    private func isSameDuration(_ a: SleepDuration, _ b: SleepDuration) -> Bool {
        switch (a, b) {
        case (.indefinite, .indefinite): return true
        case (.minutes(let x), .minutes(let y)): return x == y
        default: return false
        }
    }

    // MARK: - Actions

    @objc private func toggleSleep() {
        toggle()
    }

    @objc private func setModeDisplaySleep() {
        let wasActive = sleepPreventer.isActive
        if wasActive { sleepPreventer.disable() }
        sleepPreventer.mode = .preventDisplaySleep
        if wasActive { sleepPreventer.enable() }
        buildMenu()
    }

    @objc private func setModeSystemSleep() {
        let wasActive = sleepPreventer.isActive
        if wasActive { sleepPreventer.disable() }
        sleepPreventer.mode = .preventSystemSleepOnly
        if wasActive { sleepPreventer.enable() }
        buildMenu()
    }

    @objc private func setDuration(_ sender: NSMenuItem) {
        guard let item = sender as? DurationMenuItem else { return }
        selectedDuration = item.duration
        // If currently active with a timer, restart with new duration
        if sleepPreventer.isActive {
            cancelTimer()
            startTimer(for: selectedDuration)
            updateStatusItemAppearance()
        }
        buildMenu()
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.isEnabled.toggle()
        buildMenu()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "NoSleep 1.0"
        alert.informativeText = "Keeps your Mac awake using IOPMAssertion.\nNo special permissions required.\n\nMIT License"
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

// MARK: - Helper: DurationMenuItem carries a SleepDuration payload

private final class DurationMenuItem: NSMenuItem {
    let duration: SleepDuration
    init(duration: SleepDuration) {
        self.duration = duration
        super.init(title: "", action: nil, keyEquivalent: "")
    }
    required init(coder: NSCoder) { fatalError("init(coder:) not supported") }
}
