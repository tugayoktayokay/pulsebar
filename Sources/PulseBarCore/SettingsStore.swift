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

    public init(
        language: AppLanguage = .system,
        refreshInterval: RefreshInterval = .balanced,
        showCPUInMenuBar: Bool = true,
        showRAMInMenuBar: Bool = true,
        hosts: [MonitoredHost] = []
    ) {
        self.language = language
        self.refreshInterval = refreshInterval
        self.showCPUInMenuBar = showCPUInMenuBar
        self.showRAMInMenuBar = showRAMInMenuBar
        self.hosts = hosts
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
