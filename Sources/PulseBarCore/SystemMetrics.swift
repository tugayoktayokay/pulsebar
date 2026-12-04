import Foundation
import Darwin
import IOKit
import IOKit.ps

public enum ThermalLevel: String, Equatable, Sendable {
    case nominal
    case fair
    case serious
    case critical
}

public enum MemoryPressureLevel: String, Equatable, Sendable {
    case normal
    case warn
    case critical
}

public struct MemoryBreakdown: Equatable, Sendable {
    public let appGB: Double
    public let wiredGB: Double
    public let compressedGB: Double
    public let cachedGB: Double
    public let freeGB: Double
    public let swapUsedGB: Double
    public let swapTotalGB: Double
    public let pressure: MemoryPressureLevel

    public init(
        appGB: Double = 0,
        wiredGB: Double = 0,
        compressedGB: Double = 0,
        cachedGB: Double = 0,
        freeGB: Double = 0,
        swapUsedGB: Double = 0,
        swapTotalGB: Double = 0,
        pressure: MemoryPressureLevel = .normal
    ) {
        self.appGB = appGB
        self.wiredGB = wiredGB
        self.compressedGB = compressedGB
        self.cachedGB = cachedGB
        self.freeGB = freeGB
        self.swapUsedGB = swapUsedGB
        self.swapTotalGB = swapTotalGB
        self.pressure = pressure
    }
}

public struct NetworkThroughput: Equatable, Sendable {
    public let downloadBytesPerSec: Double
    public let uploadBytesPerSec: Double

    public init(downloadBytesPerSec: Double = 0, uploadBytesPerSec: Double = 0) {
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
    }

    public static func formatSpeed(_ bytesPerSec: Double) -> String {
        let clamped = max(0, bytesPerSec)
        if clamped >= 1_048_576 {
            return String(format: "%.1f MB/s", clamped / 1_048_576.0)
        } else if clamped >= 1024 {
            return String(format: "%.0f KB/s", clamped / 1024.0)
        } else if clamped >= 1 {
            return String(format: "%.0f B/s", clamped)
        }
        return "0 KB/s"
    }
}

public struct BatterySnapshot: Equatable, Sendable {
    public let percentage: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?
    public let cycleCount: Int?
    public let healthPercent: Int?
    public let watts: Double?

    public init(
        percentage: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        timeRemainingMinutes: Int?,
        cycleCount: Int? = nil,
        healthPercent: Int? = nil,
        watts: Double? = nil
    ) {
        self.percentage = percentage
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
        self.cycleCount = cycleCount
        self.healthPercent = healthPercent
        self.watts = watts
    }
}

public struct SystemSnapshot: Equatable, Sendable {
    public let cpuPercent: Double
    public let cpuUserPercent: Double
    public let cpuSystemPercent: Double
    public let memoryUsedGB: Double
    public let memoryTotalGB: Double
    public let memoryPercent: Double
    public let memoryBreakdown: MemoryBreakdown
    public let diskFreeGB: Double
    public let diskTotalGB: Double
    public let thermal: ThermalLevel
    public let battery: BatterySnapshot?
    public let network: NetworkThroughput
    public let load1: Double
    public let load5: Double
    public let load15: Double
    public let uptimeSeconds: TimeInterval
    public let coreCount: Int

    public init(
        cpuPercent: Double,
        cpuUserPercent: Double = 0,
        cpuSystemPercent: Double = 0,
        memoryUsedGB: Double,
        memoryTotalGB: Double,
        memoryPercent: Double,
        memoryBreakdown: MemoryBreakdown = MemoryBreakdown(),
        diskFreeGB: Double,
        diskTotalGB: Double,
        thermal: ThermalLevel,
        battery: BatterySnapshot?,
        network: NetworkThroughput = NetworkThroughput(),
        load1: Double = 0,
        load5: Double = 0,
        load15: Double = 0,
        uptimeSeconds: TimeInterval = 0,
        coreCount: Int = 1
    ) {
        self.cpuPercent = cpuPercent
        self.cpuUserPercent = cpuUserPercent
        self.cpuSystemPercent = cpuSystemPercent
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.memoryPercent = memoryPercent
        self.memoryBreakdown = memoryBreakdown
        self.diskFreeGB = diskFreeGB
        self.diskTotalGB = diskTotalGB
        self.thermal = thermal
        self.battery = battery
        self.network = network
        self.load1 = load1
        self.load5 = load5
        self.load15 = load15
        self.uptimeSeconds = uptimeSeconds
        self.coreCount = coreCount
    }

    public static func formatGB(_ gb: Double) -> String {
        if gb >= 100 {
            return String(format: "%.0fG", gb)
        }
        return String(format: "%.1fG", gb)
    }

    public static func formatUptime(_ seconds: TimeInterval, isTurkish: Bool) -> String {
        let totalMinutes = max(0, Int(seconds) / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let mins = totalMinutes % 60
        if days > 0 {
            return isTurkish ? "\(days)g \(hours)s" : "\(days)d \(hours)h"
        }
        if hours > 0 {
            return isTurkish ? "\(hours)s \(mins)dk" : "\(hours)h \(mins)m"
        }
        return isTurkish ? "\(mins)dk" : "\(mins)m"
    }
}

/// Zero-subprocess native Mach / IOKit / getifaddrs system telemetry sampler.
public final class SystemMetricsSampler {
    private var previousCPUInfo: host_cpu_load_info?
    private var previousNetBytes: (inBytes: UInt64, outBytes: UInt64, timestamp: TimeInterval)?

    public init() {}

    public func sample() -> SystemSnapshot {
        let cpu = sampleCPU()
        let mem = sampleMemory()
        let disk = sampleDisk()
        let thermal = sampleThermal()
        let battery = sampleBattery()
        let network = sampleNetwork()
        let load = sampleLoadAverage()
        let uptime = ProcessInfo.processInfo.systemUptime
        let cores = max(1, ProcessInfo.processInfo.activeProcessorCount)

        return SystemSnapshot(
            cpuPercent: cpu.total,
            cpuUserPercent: cpu.user,
            cpuSystemPercent: cpu.system,
            memoryUsedGB: mem.usedGB,
            memoryTotalGB: mem.totalGB,
            memoryPercent: mem.percent,
            memoryBreakdown: mem.breakdown,
            diskFreeGB: disk.freeGB,
            diskTotalGB: disk.totalGB,
            thermal: thermal,
            battery: battery,
            network: network,
            load1: load.0,
            load5: load.1,
            load15: load.2,
            uptimeSeconds: uptime,
            coreCount: cores
        )
    }

    private func sampleCPU() -> (total: Double, user: Double, system: Double) {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        var info = host_cpu_load_info()

        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0, 0) }

        defer { previousCPUInfo = info }
        guard let prev = previousCPUInfo else { return (0, 0, 0) }

        let userDiff = Double(info.cpu_ticks.0 &- prev.cpu_ticks.0)
        let sysDiff = Double(info.cpu_ticks.1 &- prev.cpu_ticks.1)
        let idleDiff = Double(info.cpu_ticks.2 &- prev.cpu_ticks.2)
        let niceDiff = Double(info.cpu_ticks.3 &- prev.cpu_ticks.3)

        let total = userDiff + sysDiff + idleDiff + niceDiff
        guard total > 0 else { return (0, 0, 0) }
        let userPct = min(max(((userDiff + niceDiff) / total) * 100.0, 0), 100)
        let sysPct = min(max((sysDiff / total) * 100.0, 0), 100)
        let activePct = min(max(userPct + sysPct, 0), 100)
        return (activePct, userPct, sysPct)
    }

    private func sampleMemory() -> (usedGB: Double, totalGB: Double, percent: Double, breakdown: MemoryBreakdown) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return (0, totalGB, 0, MemoryBreakdown())
        }

        let pageSize = Double(vm_kernel_page_size)
        let gbDiv = 1_073_741_824.0

        // Match Activity Monitor "Memory Used" = App (internal - purgeable) + Wired + Compressed
        let appBytes = max(0, (Double(vmStats.internal_page_count) - Double(vmStats.purgeable_count)) * pageSize)
        let wiredBytes = Double(vmStats.wire_count) * pageSize
        let compressedBytes = Double(vmStats.compressor_page_count) * pageSize
        let cachedBytes = (Double(vmStats.external_page_count) + Double(vmStats.purgeable_count)) * pageSize
        let freeBytes = Double(vmStats.free_count) * pageSize

        let usedBytes = max(0, appBytes + wiredBytes + compressedBytes)
        let usedGB = usedBytes / gbDiv
        let percent = totalBytes > 0 ? min(max((usedBytes / totalBytes) * 100.0, 0), 100) : 0

        let swap = sampleSwap()
        let pressure = sampleMemoryPressure(fallbackPercent: percent)

        let breakdown = MemoryBreakdown(
            appGB: appBytes / gbDiv,
            wiredGB: wiredBytes / gbDiv,
            compressedGB: compressedBytes / gbDiv,
            cachedGB: cachedBytes / gbDiv,
            freeGB: freeBytes / gbDiv,
            swapUsedGB: swap.usedGB,
            swapTotalGB: swap.totalGB,
            pressure: pressure
        )
        return (usedGB, totalGB, percent, breakdown)
    }

    private func sampleSwap() -> (usedGB: Double, totalGB: Double) {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let res = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        guard res == 0 else { return (0, 0) }
        let gbDiv = 1_073_741_824.0
        return (Double(swap.xsu_used) / gbDiv, Double(swap.xsu_total) / gbDiv)
    }

    private func sampleMemoryPressure(fallbackPercent: Double) -> MemoryPressureLevel {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            switch level {
            case 4: return .critical
            case 2: return .warn
            default: return .normal
            }
        }
        if fallbackPercent >= 90 { return .critical }
        if fallbackPercent >= 78 { return .warn }
        return .normal
    }

    private func sampleNetwork() -> NetworkThroughput {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return NetworkThroughput()
        }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr

        while let ptr = cursor {
            let flags = Int32(ptr.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback,
               let addr = ptr.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let namePtr = ptr.pointee.ifa_name,
               let dataPtr = ptr.pointee.ifa_data
            {
                let name = String(cString: namePtr)
                // Count physical/primary interfaces (en*, bridge*, pdp_ip*) and skip virtual duplicates
                if name.hasPrefix("en") || name.hasPrefix("pdp_ip") {
                    let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    totalIn &+= UInt64(ifData.ifi_ibytes)
                    totalOut &+= UInt64(ifData.ifi_obytes)
                }
            }
            cursor = ptr.pointee.ifa_next
        }

        let now = ProcessInfo.processInfo.systemUptime
        defer { previousNetBytes = (totalIn, totalOut, now) }

        guard let prev = previousNetBytes else {
            return NetworkThroughput()
        }
        let dt = now - prev.timestamp
        guard dt > 0.05 else { return NetworkThroughput() }

        let inDelta = totalIn >= prev.inBytes ? Double(totalIn - prev.inBytes) : 0
        let outDelta = totalOut >= prev.outBytes ? Double(totalOut - prev.outBytes) : 0
        return NetworkThroughput(
            downloadBytesPerSec: inDelta / dt,
            uploadBytesPerSec: outDelta / dt
        )
    }

    private func sampleLoadAverage() -> (Double, Double, Double) {
        var averages = [Double](repeating: 0, count: 3)
        let count = getloadavg(&averages, 3)
        guard count == 3 else { return (0, 0, 0) }
        return (averages[0], averages[1], averages[2])
    }

    private func sampleDisk() -> (freeGB: Double, totalGB: Double) {
        let url = URL(fileURLWithPath: "/")
        if let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) {
            let total = Double(values.volumeTotalCapacity ?? 0) / 1_000_000_000.0
            let free = Double(values.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
            return (free, total)
        }
        return (0, 0)
    }

    private func sampleThermal() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }

    private func sampleBattery() -> BatterySnapshot? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              let first = sources.first,
              let desc = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any]
        else {
            return nil
        }

        let current = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 0
        let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
        let pct = maxCap > 0 ? min(max(Int((Double(current) / Double(maxCap)) * 100.0), 0), 100) : 0
        let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        let powerState = desc[kIOPSPowerSourceStateKey as String] as? String ?? ""
        let isPluggedIn = powerState == (kIOPSACPowerValue as String)
        let rawMinutes = desc[kIOPSTimeToEmptyKey as String] as? Int
        let validMinutes = (rawMinutes != nil && rawMinutes! > 0 && rawMinutes! < 3000) ? rawMinutes : nil

        let smart = readSmartBatteryDetails()

        return BatterySnapshot(
            percentage: pct,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            timeRemainingMinutes: validMinutes,
            cycleCount: smart.cycleCount,
            healthPercent: smart.healthPercent,
            watts: smart.watts
        )
    }

    private func readSmartBatteryDetails() -> (cycleCount: Int?, healthPercent: Int?, watts: Double?) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return (nil, nil, nil) }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsRef?.takeRetainedValue() as? [String: Any]
        else {
            return (nil, nil, nil)
        }

        let cycles = props["CycleCount"] as? Int
        let designCap = props["DesignCapacity"] as? Int
        let rawMaxCap = (props["AppleRawMaxCapacity"] as? Int) ?? (props["MaxCapacity"] as? Int)
        var health: Int?
        if let d = designCap, d > 0, let m = rawMaxCap, m > 0 {
            health = min(100, max(1, Int((Double(m) / Double(d) * 100.0).rounded())))
        }

        var watts: Double?
        if let voltageMV = props["Voltage"] as? Int,
           let amperageMA = props["Amperage"] as? Int,
           voltageMV > 0
        {
            let w = abs(Double(voltageMV) * Double(amperageMA)) / 1_000_000.0
            if w > 0.1 && w < 250 {
                watts = w
            }
        }
        return (cycles, health, watts)
    }
}
