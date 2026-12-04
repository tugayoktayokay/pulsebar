import Foundation
import SwiftUI
import AppKit
import ServiceManagement
import PulseBarCore

@MainActor
final class AppState: ObservableObject {
    @Published var settings: PulseBarSettings
    @Published var snapshot: SystemSnapshot
    @Published var isAwake: Bool = false
    @Published var awakeDuration: AwakeDuration = .indefinite
    @Published var awakeRemaining: String?
    @Published var listeningPorts: [ListeningPort] = []
    @Published var isScanningPorts: Bool = false
    @Published var hostResults: [UUID: HostProbeResult] = [:]
    @Published var isProbingHosts: Bool = false
    @Published var launchAtLogin: Bool = false

    private let store = SettingsStore()
    private let sampler = SystemMetricsSampler()
    private let awakeController = AwakeController()
    private var timer: Timer?
    private var isPopoverOpen = false

    var onStatusBarUpdate: (() -> Void)?

    init() {
        let loaded = store.load()
        self.settings = loaded
        self.snapshot = sampler.sample()
        self.launchAtLogin = Self.readLaunchAtLogin()
        startTimer()
    }

    func setPopoverOpen(_ open: Bool) {
        isPopoverOpen = open
        if open {
            refreshMetrics()
            refreshPorts()
            refreshHosts()
        }
    }

    func updateSettings(_ transform: (inout PulseBarSettings) -> Void) {
        let oldInterval = settings.refreshInterval
        transform(&settings)
        store.save(settings)
        if settings.refreshInterval != oldInterval {
            startTimer()
        }
        onStatusBarUpdate?()
    }

    func toggleAwake(duration: AwakeDuration? = nil) {
        if let dur = duration {
            if isAwake && awakeDuration == dur {
                awakeController.stop()
            } else {
                _ = awakeController.start(duration: dur)
            }
        } else {
            if isAwake {
                awakeController.stop()
            } else {
                _ = awakeController.start(duration: awakeDuration)
            }
        }
        syncAwakeState()
        onStatusBarUpdate?()
    }

    func refreshMetrics() {
        snapshot = sampler.sample()
        if awakeController.checkExpiration() {
            syncAwakeState()
        } else if isAwake {
            awakeRemaining = awakeController.remainingFormatted()
        }
        onStatusBarUpdate?()
    }

    func refreshPorts() {
        guard !isScanningPorts else { return }
        isScanningPorts = true
        DispatchQueue.global(qos: .userInitiated).async {
            let ports = PortScanner.scanListeningPorts()
            DispatchQueue.main.async { [weak self] in
                self?.listeningPorts = ports
                self?.isScanningPorts = false
            }
        }
    }

    func killPort(_ port: ListeningPort, force: Bool = false) {
        _ = PortScanner.killProcess(pid: port.pid, force: force)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshPorts()
        }
    }

    func openPortInBrowser(_ port: ListeningPort) {
        if let url = port.localhostURL {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshHosts() {
        let hosts = settings.hosts
        guard !hosts.isEmpty, !isProbingHosts else { return }
        isProbingHosts = true
        DispatchQueue.global(qos: .utility).async {
            var map: [UUID: HostProbeResult] = [:]
            let group = DispatchGroup()
            let lock = NSLock()
            for host in hosts {
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    let result = HostMonitor.probe(host: host, timeoutSec: 0.7)
                    lock.lock()
                    map[host.id] = result
                    lock.unlock()
                    group.leave()
                }
            }
            group.wait()
            DispatchQueue.main.async { [weak self] in
                self?.hostResults = map
                self?.isProbingHosts = false
            }
        }
    }

    func addHost(name: String, host: String, port: Int) {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = MonitoredHost(
            name: trimmedName.isEmpty ? trimmedHost : trimmedName,
            host: trimmedHost,
            port: max(1, min(65535, port))
        )
        updateSettings { $0.hosts.append(entry) }
        refreshHosts()
    }

    func removeHost(_ host: MonitoredHost) {
        updateSettings { $0.hosts.removeAll { $0.id == host.id } }
        hostResults.removeValue(forKey: host.id)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Ignore if running outside /Applications bundle
            }
        }
        launchAtLogin = Self.readLaunchAtLogin()
    }

    func menuBarTitle() -> String {
        var parts: [String] = []
        if settings.showCPUInMenuBar {
            parts.append(String(format: "%d%%", Int(snapshot.cpuPercent.rounded())))
        }
        if settings.showRAMInMenuBar {
            parts.append(SystemSnapshot.formatGB(snapshot.memoryUsedGB))
        }
        let body = parts.isEmpty ? "" : parts.joined(separator: " · ")
        if isAwake {
            return body.isEmpty ? "⚡" : "⚡ \(body)"
        }
        return body
    }

    private func syncAwakeState() {
        isAwake = awakeController.isActive
        awakeDuration = awakeController.activeDuration
        awakeRemaining = awakeController.remainingFormatted()
    }

    private func startTimer() {
        timer?.invalidate()
        let interval = TimeInterval(settings.refreshInterval.rawValue)
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMetrics()
            }
        }
        t.tolerance = interval * 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private static func readLaunchAtLogin() -> Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }
}
