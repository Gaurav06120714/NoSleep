import IOKit.pwr_mgt
import Foundation

/// Modes that control which type of sleep is suppressed.
enum SleepPreventionMode {
    /// Prevents both display and system sleep (most aggressive).
    case preventDisplaySleep
    /// Allows display sleep but keeps the CPU/system awake.
    case preventSystemSleepOnly

    fileprivate var assertionType: String {
        switch self {
        case .preventDisplaySleep:
            return kIOPMAssertionTypeNoDisplaySleep as String
        case .preventSystemSleepOnly:
            // kIOPMAssertionTypeNoSystemSleep raw value (not always bridged to Swift)
            return "PreventSystemSleep"
        }
    }
}

/// Wraps `IOPMAssertion` to prevent macOS from sleeping.
final class SleepPreventer {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isActive = false
    var mode: SleepPreventionMode = .preventDisplaySleep

    // MARK: - Public interface

    func enable() {
        guard !isActive else { return }
        let result = IOPMAssertionCreateWithName(
            mode.assertionType as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "NoSleep active" as CFString,
            &assertionID
        )
        if result == kIOReturnSuccess {
            isActive = true
        }
    }

    func disable() {
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isActive = false
    }

    func toggle() {
        isActive ? disable() : enable()
    }

    // MARK: - Safety net

    deinit {
        if isActive {
            IOPMAssertionRelease(assertionID)
        }
    }
}
