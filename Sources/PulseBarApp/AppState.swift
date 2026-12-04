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
    @Published var topProcesses: [RunningProcess] = []
    @Published var processSort: ProcessSortMode = .memory
    @Published var isScanningProcesses: Bool = false
    @Published var processFeedback: String?
    @Published var cpuHistory: [Double] = []
    @Published var ramHistory: [Double] = []
    @Published var hostResults: [UUID: HostProbeResult] = [:]
    @Published var isProbingHosts: Bool = false
    @Published var launchAtLogin: Bool = false
    @Published var launchAtLoginError: String?
    @Published var isInApplicationsFolder: Bool = false
    @Published var portFeedback: String?

    private let store = SettingsStore()
    private let sampler = SystemMetricsSampler()
    private let awakeController = AwakeController()
    private var timer: Timer?
    private var awakeTickTimer: Timer?
    private var processTimer: Timer?
    private var isPopoverOpen = false
    private let maxHistoryCount = 40

    var onStatusBarUpdate: (() -> Void)?

    init() {
        let loaded = store.load()
        self.settings = loaded
        self.snapshot = sampler.sample()
        self.launchAtLogin = Self.readLaunchAtLogin()
        self.isInApplicationsFolder = Bundle.main.bundlePath.hasPrefix("/Applications/")
        if loaded.awakeAutoStart {
            _ = awakeController.start(duration: .indefinite, allowDisplaySleep: loaded.awakeAllowDisplaySleep)
            syncAwakeState()
        }
        startTimer()
    }

    func setPopoverOpen(_ open: Bool) {
        isPopoverOpen = open
        isInApplicationsFolder = Bundle.main.bundlePath.hasPrefix("/Applications/")
        launchAtLogin = Self.readLaunchAtLogin()
        if launchAtLogin { launchAtLoginError = nil }
        updateAwakeCountdownTimer()
        updateProcessTimer()
        if open {
            refreshMetrics()
            refreshProcesses()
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
                _ = awakeController.start(duration: dur, allowDisplaySleep: settings.awakeAllowDisplaySleep)
            }
        } else {
            if isAwake {
                awakeController.stop()
            } else {
                _ = awakeController.start(duration: awakeDuration, allowDisplaySleep: settings.awakeAllowDisplaySleep)
            }
        }
        syncAwakeState()
        updateAwakeCountdownTimer()
        onStatusBarUpdate?()
    }

    func setAwakeAllowDisplaySleep(_ allow: Bool) {
        updateSettings { $0.awakeAllowDisplaySleep = allow }
        if isAwake {
            _ = awakeController.start(duration: awakeDuration, allowDisplaySleep: allow)
            syncAwakeState()
            updateAwakeCountdownTimer()
            onStatusBarUpdate?()
        }
    }

    func sleepDisplayNow() {
        if isAwake && !settings.awakeAllowDisplaySleep {
            setAwakeAllowDisplaySleep(true)
        } else if !isAwake {
            updateSettings { $0.awakeAllowDisplaySleep = true }
            _ = awakeController.start(duration: awakeDuration, allowDisplaySleep: true)
            syncAwakeState()
            updateAwakeCountdownTimer()
            onStatusBarUpdate?()
        }
        AwakeController.sleepDisplayNow()
    }

    func toggleAwakeWithHUD() {
        toggleAwake()
        let lang = settings.language
        NSSound(named: "Pop")?.play()
        if isAwake {
            let durLabel = awakeDuration.shortLabel(isTurkish: L10n.isTurkish(lang))
            let modeLabel = settings.awakeAllowDisplaySleep
                ? L10n.t("Ekran kapanabilir", "Display may sleep", lang: lang)
                : L10n.t("Ekran da açık", "Display stays on", lang: lang)
            FloatingHUDController.shared.showToast(
                icon: settings.awakeAllowDisplaySleep ? "moon.stars.fill" : "bolt.fill",
                title: L10n.t("Uyanık Tut Aktif", "Keep Awake Active", lang: lang),
                subtitle: "\(modeLabel) · \(durLabel) (⌥⇧A)",
                tint: .orange
            )
        } else {
            FloatingHUDController.shared.showToast(
                icon: "moon.zzz.fill",
                title: L10n.t("Uyanık Tut Kapatıldı", "Keep Awake Disabled", lang: lang),
                subtitle: L10n.t("Normal uyku düzenine dönüldü", "Normal sleep restored", lang: lang),
                tint: .secondary
            )
        }
    }

    func refreshMetrics() {
        snapshot = sampler.sample()
        cpuHistory.append(snapshot.cpuPercent)
        if cpuHistory.count > maxHistoryCount {
            cpuHistory.removeFirst(cpuHistory.count - maxHistoryCount)
        }
        ramHistory.append(snapshot.memoryPercent)
        if ramHistory.count > maxHistoryCount {
            ramHistory.removeFirst(ramHistory.count - maxHistoryCount)
        }
        if awakeController.checkExpiration() {
            syncAwakeState()
        } else if isAwake {
            if settings.awakeStopOnLowBattery,
               let bat = snapshot.battery,
               !bat.isPluggedIn,
               bat.percentage <= settings.awakeLowBatteryPercent {
                awakeController.stop()
                syncAwakeState()
                updateAwakeCountdownTimer()
            } else {
                awakeRemaining = awakeController.remainingFormatted()
            }
        }
        onStatusBarUpdate?()
    }

    func refreshProcesses() {
        guard !isScanningProcesses else { return }
        isScanningProcesses = true
        let sort = processSort
        DispatchQueue.global(qos: .userInitiated).async {
            let list = ProcessMonitor.scanTopProcesses(sortBy: sort, limit: 25)
            DispatchQueue.main.async { [weak self] in
                self?.topProcesses = list
                self?.isScanningProcesses = false
            }
        }
    }

    func setProcessSort(_ mode: ProcessSortMode) {
        guard processSort != mode else { return }
        processSort = mode
        refreshProcesses()
    }

    func killProcess(_ proc: RunningProcess, force: Bool = false) {
        let lang = settings.language
        let ok = ProcessMonitor.killProcess(pid: proc.pid, force: force)
        if !ok {
            let msg = L10n.t(
                "PID \(proc.pid) sonlandırılamadı (sistem/yetki korumalı).",
                "Failed to stop PID \(proc.pid) (protected or already exited).",
                lang: lang
            )
            showProcessFeedback(msg)
            FloatingHUDController.shared.showToast(icon: "exclamationmark.triangle.fill", title: msg, tint: .red)
            return
        }
        let sig = force ? "SIGKILL" : "SIGTERM"
        let msg = L10n.t(
            "\(proc.name) (PID \(proc.pid)) için \(sig) gönderildi",
            "Sent \(sig) to \(proc.name) (PID \(proc.pid))",
            lang: lang
        )
        showProcessFeedback(msg)
        NSSound(named: "Tink")?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.refreshProcesses()
            self?.refreshMetrics()
        }
    }

    private func showProcessFeedback(_ message: String) {
        processFeedback = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.processFeedback == message {
                self?.processFeedback = nil
            }
        }
    }

    private func updateProcessTimer() {
        processTimer?.invalidate()
        processTimer = nil
        guard isPopoverOpen else { return }
        let t = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshProcesses()
            }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        processTimer = t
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
        let lang = settings.language
        let ok = PortScanner.killProcess(pid: port.pid, force: force)
        if !ok {
            let msg = L10n.t(
                "PID \(port.pid) sonlandırılamadı (yetki/EPERM veya süreç kapalı).",
                "Failed to stop PID \(port.pid) (permission denied or already exited).",
                lang: lang
            )
            showPortFeedback(msg)
            FloatingHUDController.shared.showToast(icon: "exclamationmark.triangle.fill", title: msg, tint: .red)
            return
        }

        let signalName = force ? "SIGKILL" : "SIGTERM"
        let msg = L10n.t(
            ":\(port.port) (\(port.processName)) için \(signalName) gönderildi",
            "Sent \(signalName) to :\(port.port) (\(port.processName))",
            lang: lang
        )
        showPortFeedback(msg)
        NSSound(named: "Tink")?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.refreshPorts()
        }
    }

    private func showPortFeedback(_ message: String) {
        portFeedback = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.portFeedback == message {
                self?.portFeedback = nil
            }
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
        launchAtLoginError = nil
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                    if SMAppService.mainApp.status == .requiresApproval {
                        launchAtLoginError = L10n.t(
                            "Sistem Ayarları → Genel → Giriş Öğeleri'nden PulseBar'a izin verin.",
                            "Allow PulseBar in System Settings → General → Login Items.",
                            lang: settings.language
                        )
                    }
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                let inApps = Bundle.main.bundlePath.hasPrefix("/Applications/")
                launchAtLoginError = inApps
                    ? error.localizedDescription
                    : L10n.t(
                        "Girişte başlatma için uygulamayı /Applications içine taşıyın.",
                        "Move the app to /Applications to enable Launch at Login.",
                        lang: settings.language
                    )
            }
        }
        launchAtLogin = Self.readLaunchAtLogin()
    }

    func menuBarTitle() -> String {
        var parts: [String] = []
        if settings.showCPUInMenuBar {
            parts.append(String(format: "CPU %d%%", Int(snapshot.cpuPercent.rounded())))
        }
        if settings.showRAMInMenuBar {
            parts.append(String(format: "RAM %d%%", Int(snapshot.memoryPercent.rounded())))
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

    private func updateAwakeCountdownTimer() {
        awakeTickTimer?.invalidate()
        awakeTickTimer = nil
        guard isPopoverOpen && isAwake else { return }
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.awakeController.checkExpiration() {
                    self.syncAwakeState()
                    self.updateAwakeCountdownTimer()
                    self.onStatusBarUpdate?()
                } else {
                    self.awakeRemaining = self.awakeController.remainingFormatted()
                }
            }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        awakeTickTimer = t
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
