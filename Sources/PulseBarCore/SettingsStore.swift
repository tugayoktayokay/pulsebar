import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case system
    case tr
    case en
}

public enum RefreshInterval: Int, CaseIterable, Codable, Sendable {
    case fast = 3
    case balanced = 5
    case eco = 10
}

public struct PulseBarSettings: Codable, Equatable, Sendable {
    public var language: AppLanguage
    public var refreshInterval: RefreshInterval
    public var showCPUInMenuBar: Bool
    public var showRAMInMenuBar: Bool
    public var hosts: [MonitoredHost]
    public var awakeAllowDisplaySleep: Bool
    public var awakeAutoStart: Bool
    public var awakeStopOnLowBattery: Bool
    public var awakeLowBatteryPercent: Int

    public init(
        language: AppLanguage = .system,
        refreshInterval: RefreshInterval = .balanced,
        showCPUInMenuBar: Bool = true,
        showRAMInMenuBar: Bool = true,
        hosts: [MonitoredHost] = [],
        awakeAllowDisplaySleep: Bool = true,
        awakeAutoStart: Bool = false,
        awakeStopOnLowBattery: Bool = true,
        awakeLowBatteryPercent: Int = 20
    ) {
        self.language = language
        self.refreshInterval = refreshInterval
        self.showCPUInMenuBar = showCPUInMenuBar
        self.showRAMInMenuBar = showRAMInMenuBar
        self.hosts = hosts
        self.awakeAllowDisplaySleep = awakeAllowDisplaySleep
        self.awakeAutoStart = awakeAutoStart
        self.awakeStopOnLowBattery = awakeStopOnLowBattery
        self.awakeLowBatteryPercent = awakeLowBatteryPercent
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.refreshInterval = try c.decodeIfPresent(RefreshInterval.self, forKey: .refreshInterval) ?? .balanced
        self.showCPUInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showCPUInMenuBar) ?? true
        self.showRAMInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showRAMInMenuBar) ?? true
        self.hosts = try c.decodeIfPresent([MonitoredHost].self, forKey: .hosts) ?? []
        self.awakeAllowDisplaySleep = try c.decodeIfPresent(Bool.self, forKey: .awakeAllowDisplaySleep) ?? true
        self.awakeAutoStart = try c.decodeIfPresent(Bool.self, forKey: .awakeAutoStart) ?? false
        self.awakeStopOnLowBattery = try c.decodeIfPresent(Bool.self, forKey: .awakeStopOnLowBattery) ?? true
        self.awakeLowBatteryPercent = try c.decodeIfPresent(Int.self, forKey: .awakeLowBatteryPercent) ?? 20
    }
}

public final class SettingsStore {
    private let defaults: UserDefaults
    private let key = "dev.tugayoktayokay.pulsebar.settings.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> PulseBarSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(PulseBarSettings.self, from: data) else {
            return PulseBarSettings()
        }
        return decoded
    }

    public func save(_ settings: PulseBarSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
