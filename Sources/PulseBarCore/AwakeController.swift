import Foundation
import IOKit.pwr_mgt

public enum AwakeDuration: Int, CaseIterable, Equatable, Sendable {
    case indefinite = 0
    case minutes30 = 30
    case hours1 = 60
    case hours2 = 120
    case hours4 = 240

    public var seconds: TimeInterval? {
        self == .indefinite ? nil : TimeInterval(rawValue * 60)
    }

    public func shortLabel(isTurkish: Bool) -> String {
        switch self {
        case .indefinite: return "∞"
        case .minutes30: return isTurkish ? "30d" : "30m"
        case .hours1: return isTurkish ? "1s" : "1h"
        case .hours2: return isTurkish ? "2s" : "2h"
        case .hours4: return isTurkish ? "4s" : "4h"
        }
    }
}

/// Pure IOKit IOPMAssertion wake-lock controller (replaces Amphetamine with ~0 RAM).
public final class AwakeController {
    private var assertionID: IOPMAssertionID = 0
    public private(set) var isActive: Bool = false
    public private(set) var activeDuration: AwakeDuration = .indefinite
    public private(set) var allowDisplaySleep: Bool = true
    public private(set) var expiresAt: Date?

    public init() {}

    deinit {
        stop()
    }

    @discardableResult
    public func start(duration: AwakeDuration, allowDisplaySleep: Bool = true) -> Bool {
        stop()
        let assertionType: CFString = allowDisplaySleep
            ? (kIOPMAssertionTypePreventUserIdleSystemSleep as CFString)
            : (kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString)

        let reason = (allowDisplaySleep
            ? "PulseBar Keep System Awake (Display May Sleep)"
            : "PulseBar Keep Display & System Awake") as CFString
        var newID: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithName(
            assertionType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &newID
        )
        guard status == kIOReturnSuccess else {
            return false
        }

        assertionID = newID
        isActive = true
        activeDuration = duration
        self.allowDisplaySleep = allowDisplaySleep
        if let sec = duration.seconds {
            expiresAt = Date().addingTimeInterval(sec)
        } else {
            expiresAt = nil
        }
        return true
    }

    /// Puts the display to sleep immediately while keeping any active system wake-lock intact.
    public static func sleepDisplayNow() {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["displaysleepnow"]
        try? proc.run()
    }

    public func stop() {
        if isActive && assertionID != 0 {
            IOPMAssertionRelease(assertionID)
        }
        assertionID = 0
        isActive = false
        expiresAt = nil
    }

    /// Checks expiration against current time; returns true if it just expired.
    @discardableResult
    public func checkExpiration(now: Date = Date()) -> Bool {
        guard isActive, let exp = expiresAt else { return false }
        if now >= exp {
            stop()
            return true
        }
        return false
    }

    public func remainingFormatted(now: Date = Date()) -> String? {
        guard isActive else { return nil }
        guard let exp = expiresAt else { return "∞" }
        let rem = max(0, Int(exp.timeIntervalSince(now)))
        let h = rem / 3600
        let m = (rem % 3600) / 60
        let s = rem % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}
