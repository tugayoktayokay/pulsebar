import SwiftUI
import AppKit
import PulseBarCore

enum PulseTab: Hashable {
    case overview
    case ports
    case hosts
    case settings
}

struct PopoverView: View {
    @ObservedObject var state: AppState
    @State private var tab: PulseTab = .overview
    @State private var showAbout = false
    @State private var portFilter = ""
    @State private var newHostName = ""
    @State private var newHostAddr = ""
    @State private var newHostPort = "22"

    private var lang: AppLanguage { state.settings.language }
    private var isTR: Bool { L10n.isTurkish(lang) }

    var body: some View {
        VStack(spacing: 0) {
            header
            UpdateBannerView(isTurkish: L10n.isTurkish(lang))
            Divider().opacity(0.4)
            tabBar
            Divider().opacity(0.3)

            Group {
                if showAbout {
                    aboutView
                } else {
                    switch tab {
                    case .overview: overviewTab
                    case .ports: portsTab
                    case .hosts: hostsTab
                    case .settings: settingsTab
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 360, height: 470)
        .background(.thickMaterial)
        .scrollIndicators(.hidden)
    }

    // MARK: - Header
    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.accentColor)
            Text("PulseBar")
                .font(.system(size: 14, weight: .semibold))

            thermalBadge

            Spacer()

            Button {
                showAbout.toggle()
            } label: {
                Image(systemName: showAbout ? "xmark.circle.fill" : "info.circle")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Hakkında", "About", lang: lang))

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Çıkış", "Quit", lang: lang))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var thermalBadge: some View {
        let color: Color = {
            switch state.snapshot.thermal {
            case .nominal: return .green
            case .fair: return .yellow
            case .serious: return .orange
            case .critical: return .red
            }
        }()
        return HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(L10n.thermalLabel(state.snapshot.thermal, lang: lang))
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Color.primary.opacity(0.06))
        .clipShape(Capsule())
    }

    // MARK: - Tab Bar
    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton(.overview, icon: "gauge.medium", title: L10n.t("Sistem", "System", lang: lang))
            tabButton(.ports, icon: "network", title: L10n.t("Portlar", "Ports", lang: lang), badge: state.listeningPorts.count)
            tabButton(.hosts, icon: "server.rack", title: L10n.t("Ağ", "Hosts", lang: lang))
            tabButton(.settings, icon: "slider.horizontal.3", title: L10n.t("Ayar", "Prefs", lang: lang))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func tabButton(_ target: PulseTab, icon: String, title: String, badge: Int? = nil) -> some View {
        let active = !showAbout && tab == target
        return Button {
            showAbout = false
            tab = target
            if target == .ports { state.refreshPorts() }
            if target == .hosts { state.refreshHosts() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 11))
                Text(title).font(.system(size: 11, weight: active ? .semibold : .medium))
                if let b = badge, b > 0 {
                    Text("\(b)")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(active ? Color.white.opacity(0.24) : Color.primary.opacity(0.10))
                        .foregroundStyle(active ? Color.white : Color.primary.opacity(0.85))
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(active ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(Color.primary.opacity(0.05)))
            .foregroundStyle(active ? Color.white : Color.primary.opacity(0.82))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Overview Tab
    private var overviewTab: some View {
        ScrollView {
            VStack(spacing: 10) {
                // 2x2 Bento Metrics
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    metricCard(
                        icon: "cpu",
                        title: "CPU",
                        value: String(format: "%.0f%%", state.snapshot.cpuPercent),
                        subtitle: L10n.thermalLabel(state.snapshot.thermal, lang: lang),
                        progress: state.snapshot.cpuPercent / 100.0,
                        tint: state.snapshot.cpuPercent > 80 ? .orange : .blue
                    )

                    metricCard(
                        icon: "memorychip",
                        title: "RAM",
                        value: SystemSnapshot.formatGB(state.snapshot.memoryUsedGB),
                        subtitle: "/ \(SystemSnapshot.formatGB(state.snapshot.memoryTotalGB)) (\(Int(state.snapshot.memoryPercent))%)",
                        progress: state.snapshot.memoryPercent / 100.0,
                        tint: state.snapshot.memoryPercent > 85 ? .red : .purple
                    )

                    if let bat = state.snapshot.battery {
                        metricCard(
                            icon: bat.isCharging ? "battery.100.bolt" : "battery.75",
                            title: L10n.t("Pil", "Battery", lang: lang),
                            value: "\(bat.percentage)%",
                            subtitle: bat.isCharging
                                ? L10n.t("Şarj oluyor", "Charging", lang: lang)
                                : (bat.isPluggedIn ? L10n.t("Güçte", "Plugged in", lang: lang) : L10n.t("Pilde", "On battery", lang: lang)),
                            progress: Double(bat.percentage) / 100.0,
                            tint: bat.percentage < 20 ? .red : .green
                        )
                    } else {
                        metricCard(
                            icon: "bolt.fill",
                            title: L10n.t("Güç", "Power", lang: lang),
                            value: "AC",
                            subtitle: L10n.t("Masaüstü", "Desktop", lang: lang),
                            progress: 1.0,
                            tint: .green
                        )
                    }

                    let diskUsedPct = state.snapshot.diskTotalGB > 0
                        ? (state.snapshot.diskTotalGB - state.snapshot.diskFreeGB) / state.snapshot.diskTotalGB
                        : 0
                    metricCard(
                        icon: "internaldrive",
                        title: L10n.t("Disk Boş", "Disk Free", lang: lang),
                        value: SystemSnapshot.formatGB(state.snapshot.diskFreeGB),
                        subtitle: "/ \(SystemSnapshot.formatGB(state.snapshot.diskTotalGB))",
                        progress: diskUsedPct,
                        tint: diskUsedPct > 0.9 ? .red : .teal
                    )
                }

                // Keep Awake Card (Amphetamine replacement)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: state.isAwake
                              ? (state.settings.awakeAllowDisplaySleep ? "moon.stars.fill" : "bolt.circle.fill")
                              : "moon.zzz")
                            .font(.system(size: 16))
                            .foregroundColor(state.isAwake ? .orange : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.t("Uyanık Tut", "Keep Awake", lang: lang))
                                .font(.system(size: 12, weight: .semibold))
                            Text(state.isAwake
                                 ? (state.awakeRemaining == "∞"
                                    ? (state.settings.awakeAllowDisplaySleep
                                       ? L10n.t("Aktif · Ekran kapanabilir · ∞", "Active · Display may sleep · ∞", lang: lang)
                                       : L10n.t("Aktif · Ekran + Sistem · ∞", "Active · Display + System · ∞", lang: lang))
                                    : L10n.t("Kalan: \(state.awakeRemaining ?? "")", "Remaining: \(state.awakeRemaining ?? "")", lang: lang))
                                 : (state.settings.awakeAllowDisplaySleep
                                    ? L10n.t("Ekran kapanabilir, Mac uyanık kalır", "Display sleeps, Mac stays awake", lang: lang)
                                    : L10n.t("Hem ekran hem Mac uyanık kalır", "Keep both display & Mac awake", lang: lang)))
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button {
                            state.sleepDisplayNow()
                        } label: {
                            Image(systemName: "display.trianglebadge.exclamationmark")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .padding(4)
                                .background(Color.primary.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help(L10n.t("Ekranı şimdi kapat (Mac uyanık kalsın)", "Sleep display now (keep Mac awake)", lang: lang))

                        Toggle("", isOn: Binding(
                            get: { state.isAwake },
                            set: { _ in state.toggleAwake() }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }

                    // Awake Mode selector: System Only (Display Sleeps) vs Display + System
                    HStack(spacing: 6) {
                        Button {
                            state.setAwakeAllowDisplaySleep(true)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "moon.stars")
                                    .font(.system(size: 10))
                                Text(L10n.t("Ekran Kapanabilir", "Display May Sleep", lang: lang))
                                    .font(.system(size: 10.5, weight: state.settings.awakeAllowDisplaySleep ? .semibold : .regular))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(state.settings.awakeAllowDisplaySleep ? Color.orange.opacity(0.2) : Color.primary.opacity(0.05))
                            .foregroundColor(state.settings.awakeAllowDisplaySleep ? .orange : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.setAwakeAllowDisplaySleep(false)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sun.max")
                                    .font(.system(size: 10))
                                Text(L10n.t("Ekran + Cihaz", "Display + Mac", lang: lang))
                                    .font(.system(size: 10.5, weight: !state.settings.awakeAllowDisplaySleep ? .semibold : .regular))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(!state.settings.awakeAllowDisplaySleep ? Color.orange.opacity(0.2) : Color.primary.opacity(0.05))
                            .foregroundColor(!state.settings.awakeAllowDisplaySleep ? .orange : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 6) {
                        ForEach(AwakeDuration.allCases, id: \.self) { dur in
                            let selected = state.isAwake && state.awakeDuration == dur
                            Button {
                                state.toggleAwake(duration: dur)
                            } label: {
                                Text(dur.shortLabel(isTurkish: isTR))
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(selected ? Color.orange.opacity(0.22) : Color.primary.opacity(0.06))
                                    .foregroundColor(selected ? .orange : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(11)
                .background(Color.primary.opacity(0.045))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                // Quick Active Ports Preview
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("Aktif Geliştirici Portları", "Active Listening Ports", lang: lang))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button {
                            tab = .ports
                            state.refreshPorts()
                        } label: {
                            Text(L10n.t("Tümü (\(state.listeningPorts.count))", "All (\(state.listeningPorts.count))", lang: lang))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.primary.opacity(0.85))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if state.listeningPorts.isEmpty {
                        Text(L10n.t("Dinleyen TCP port yok", "No listening TCP ports", lang: lang))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(state.listeningPorts.prefix(3)) { item in
                            portRow(item)
                        }
                    }
                }
                .padding(11)
                .background(Color.primary.opacity(0.045))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(12)
        }
    }

    private func metricCard(icon: String, title: String, value: String, subtitle: String, progress: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * min(max(progress, 0), 1)))
                }
            }
            .frame(height: 5)
        }
        .padding(10)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Ports Tab
    private var portsTab: some View {
        let filtered = state.listeningPorts.filter { item in
            if portFilter.isEmpty { return true }
            let q = portFilter.lowercased()
            return String(item.port).contains(q) || item.processName.lowercased().contains(q)
        }
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                TextField(L10n.t("Port veya süreç ara...", "Filter port or process...", lang: lang), text: $portFilter)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                Button {
                    state.refreshPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            if let fb = state.portFeedback {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.accentColor)
                    Text(fb)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.11))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .padding(.horizontal, 12)
            }

            if state.isScanningPorts && state.listeningPorts.isEmpty {
                Spacer()
                ProgressView().controlSize(.small)
                Spacer()
            } else if filtered.isEmpty {
                Spacer()
                Text(L10n.t("Eşleşen dinleyen port yok", "No matching listening ports", lang: lang))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filtered) { item in
                            portRow(item)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private func portRow(_ item: ListeningPort) -> some View {
        HStack(spacing: 8) {
            Text(":\(String(item.port))")
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Color.accentColor.opacity(0.28), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .frame(minWidth: 54, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.processName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text("PID \(item.pid) · \(item.address)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                state.openPortInBrowser(item)
            } label: {
                Image(systemName: "safari")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .help(L10n.t("Tarayıcıda Aç", "Open in Browser", lang: lang))

            Button {
                state.killPort(item, force: false)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.orange)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Süreci Sonlandır (SIGTERM)", "Terminate Process (SIGTERM)", lang: lang))

            Button {
                state.killPort(item, force: true)
            } label: {
                Image(systemName: "bolt.slash.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Zorla Öldür (SIGKILL)", "Force Kill (SIGKILL)", lang: lang))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Hosts Tab
    private var hostsTab: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                TextField(L10n.t("Ad", "Name", lang: lang), text: $newHostName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 75)
                TextField("host / IP", text: $newHostAddr)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                TextField("22", text: $newHostPort)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 44)
                Button {
                    state.addHost(name: newHostName, host: newHostAddr, port: Int(newHostPort) ?? 22)
                    newHostName = ""
                    newHostAddr = ""
                    newHostPort = "22"
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            HStack {
                Text(L10n.t("Takip Edilen Cihazlar", "Monitored Hosts", lang: lang))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    state.refreshHosts()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.clockwise")
                        Text(L10n.t("Kontrol Et", "Probe", lang: lang))
                    }
                    .font(.system(size: 10))
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
            }
            .padding(.horizontal, 12)

            if state.settings.hosts.isEmpty {
                Spacer()
                Text(L10n.t("SSH veya yerel sunucu ekleyin (ör. server.local:22)", "Add any SSH or local server (e.g. server.local:22)", lang: lang))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(state.settings.hosts) { host in
                            let res = state.hostResults[host.id]
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(res == nil ? Color.gray : (res!.reachable ? Color.green : Color.red))
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(host.name)
                                        .font(.system(size: 12, weight: .medium))
                                    Text("\(host.host):\(host.port)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if let ms = res?.latencyMs {
                                    Text("\(ms) ms")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.green)
                                } else if res != nil {
                                    Text(L10n.t("Kapalı", "Down", lang: lang))
                                        .font(.system(size: 10))
                                        .foregroundColor(.red)
                                }
                                Button {
                                    state.removeHost(host)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(Color.primary.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
    }

    // MARK: - Settings Tab
    private var settingsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                settingRow(L10n.t("Dil", "Language", lang: lang)) {
                    Picker("", selection: Binding(
                        get: { state.settings.language },
                        set: { newVal in state.updateSettings { $0.language = newVal } }
                    )) {
                        Text(L10n.t("Sistem", "System", lang: lang)).tag(AppLanguage.system)
                        Text("Türkçe").tag(AppLanguage.tr)
                        Text("English").tag(AppLanguage.en)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }

                settingRow(L10n.t("Yenileme Aralığı", "Refresh Interval", lang: lang)) {
                    Picker("", selection: Binding(
                        get: { state.settings.refreshInterval },
                        set: { newVal in state.updateSettings { $0.refreshInterval = newVal } }
                    )) {
                        Text("3s").tag(RefreshInterval.fast)
                        Text("5s").tag(RefreshInterval.balanced)
                        Text("10s").tag(RefreshInterval.eco)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 130)
                }

                Toggle(L10n.t("Menü çubuğunda CPU göster", "Show CPU in menu bar", lang: lang), isOn: Binding(
                    get: { state.settings.showCPUInMenuBar },
                    set: { v in state.updateSettings { $0.showCPUInMenuBar = v } }
                ))
                .font(.system(size: 12))

                Toggle(L10n.t("Menü çubuğunda RAM göster", "Show RAM in menu bar", lang: lang), isOn: Binding(
                    get: { state.settings.showRAMInMenuBar },
                    set: { v in state.updateSettings { $0.showRAMInMenuBar = v } }
                ))
                .font(.system(size: 12))

                Divider().opacity(0.4)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Uyanık Tut (Amphetamine Modu)", "Keep Awake (Sleep Guard)", lang: lang))
                        .font(.system(size: 12, weight: .semibold))

                    Toggle(L10n.t("Uygulama açılınca otomatik başlat", "Auto-start Keep Awake on launch", lang: lang), isOn: Binding(
                        get: { state.settings.awakeAutoStart },
                        set: { v in state.updateSettings { $0.awakeAutoStart = v } }
                    ))
                    .font(.system(size: 12))

                    Toggle(L10n.t("Pilde %20 altına düşünce otomatik durdur", "Auto-stop below 20% on battery", lang: lang), isOn: Binding(
                        get: { state.settings.awakeStopOnLowBattery },
                        set: { v in state.updateSettings { $0.awakeStopOnLowBattery = v } }
                    ))
                    .font(.system(size: 12))
                }

                Divider().opacity(0.4)

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("Kurulum & Kısayollar", "Setup & Shortcuts", lang: lang))
                        .font(.system(size: 12, weight: .semibold))

                    HStack {
                        Label(L10n.t("Uyanık Tut Aç/Kapat", "Toggle Keep Awake", lang: lang), systemImage: "bolt.fill")
                            .font(.system(size: 11.5))
                        Spacer()
                        Text("⌥ ⇧ A")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }

                    HStack {
                        Image(systemName: state.isInApplicationsFolder ? "checkmark.circle.fill" : "info.circle.fill")
                            .foregroundColor(state.isInApplicationsFolder ? .green : .secondary)
                            .font(.system(size: 11))
                        Text(state.isInApplicationsFolder
                             ? L10n.t("/Applications içinde kurulu", "Installed in /Applications", lang: lang)
                             : L10n.t("Girişte başlatma için /Applications'a taşıyın", "Move to /Applications for Login Item", lang: lang))
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                }

                Divider().opacity(0.4)

                Toggle(L10n.t("Oturum açıldığında başlat", "Launch at login", lang: lang), isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                .font(.system(size: 12))

                if let loginErr = state.launchAtLoginError {
                    Text(loginErr)
                        .font(.system(size: 10.5))
                        .foregroundColor(.orange)
                }
            }
            .padding(14)
        }
    }

    private func settingRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label).font(.system(size: 12))
            Spacer()
            content()
        }
    }

    // MARK: - About View
    private var aboutView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 38, weight: .semibold))
                .foregroundColor(.accentColor)
            Text("PulseBar v\(L10n.appVersion)")
                .font(.system(size: 16, weight: .bold))
            Text(L10n.t(
                "Geliştiriciler için ultra hafif macOS sistem, uyanık tutma, port ve ağ izleme aracı.",
                "Ultra-lightweight macOS system monitor, keep-awake, dev port killer & host probe.",
                lang: lang
            ))
            .font(.system(size: 12))
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)

            UpdateCheckButton(isTurkish: L10n.isTurkish(lang))

            Button {
                NSWorkspace.shared.open(L10n.repoURL)
            } label: {
                Label("GitHub · tugayoktayokay/pulsebar", systemImage: "arrow.up.right.square")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Text("MIT License · Tugay Oktay Okay")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding()
    }
}
