import Foundation
import Darwin
import IOKit.ps

public enum ThermalLevel: String, Equatable, Sendable {
    case nominal
    case fair
    case serious
    case critical
}

public struct BatterySnapshot: Equatable, Sendable {
    public let percentage: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?

    public init(percentage: Int, isCharging: Bool, isPluggedIn: Bool, timeRemainingMinutes: Int?) {
        self.percentage = percentage
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
    }
}

public struct SystemSnapshot: Equatable, Sendable {
    public let cpuPercent: Double
    public let memoryUsedGB: Double
    public let memoryTotalGB: Double
    public let memoryPercent: Double
    public let diskFreeGB: Double
    public let diskTotalGB: Double
    public let thermal: ThermalLevel
    public let battery: BatterySnapshot?

    public init(
        cpuPercent: Double,
        memoryUsedGB: Double,
        memoryTotalGB: Double,
        memoryPercent: Double,
        diskFreeGB: Double,
        diskTotalGB: Double,
        thermal: ThermalLevel,
        battery: BatterySnapshot?
    ) {
        self.cpuPercent = cpuPercent
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.memoryPercent = memoryPercent
        self.diskFreeGB = diskFreeGB
        self.diskTotalGB = diskTotalGB
        self.thermal = thermal
        self.battery = battery
    }

    public static func formatGB(_ gb: Double) -> String {
        if gb >= 100 {
            return String(format: "%.0fG", gb)
        }
        return String(format: "%.1fG", gb)
    }
}

/// Zero-subprocess native Mach / IOKit system telemetry sampler.
public final class SystemMetricsSampler {
    private var previousCPUInfo: host_cpu_load_info?

    public init() {}

    public func sample() -> SystemSnapshot {
        let cpu = sampleCPU()
        let mem = sampleMemory()
        let disk = sampleDisk()
        let thermal = sampleThermal()
        let battery = sampleBattery()

        return SystemSnapshot(
            cpuPercent: cpu,
            memoryUsedGB: mem.usedGB,
            memoryTotalGB: mem.totalGB,
            memoryPercent: mem.percent,
            diskFreeGB: disk.freeGB,
            diskTotalGB: disk.totalGB,
            thermal: thermal,
            battery: battery
        )
    }

    private func sampleCPU() -> Double {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        var info = host_cpu_load_info()

        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        defer { previousCPUInfo = info }
        guard let prev = previousCPUInfo else { return 0 }

        let userDiff = Double(info.cpu_ticks.0 &- prev.cpu_ticks.0)
        let sysDiff = Double(info.cpu_ticks.1 &- prev.cpu_ticks.1)
        let idleDiff = Double(info.cpu_ticks.2 &- prev.cpu_ticks.2)
        let niceDiff = Double(info.cpu_ticks.3 &- prev.cpu_ticks.3)

        let total = userDiff + sysDiff + idleDiff + niceDiff
        guard total > 0 else { return 0 }
        let active = userDiff + sysDiff + niceDiff
        return min(max((active / total) * 100.0, 0), 100)
    }

    private func sampleMemory() -> (usedGB: Double, totalGB: Double, percent: Double) {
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
            return (0, totalGB, 0)
        }

        let pageSize = Double(vm_kernel_page_size)
        // Match Activity Monitor "Memory Used" = App (internal - purgeable) + Wired + Compressed
        let appPages = Double(vmStats.internal_page_count) - Double(vmStats.purgeable_count)
        let wiredPages = Double(vmStats.wire_count)
        let compressedPages = Double(vmStats.compressor_page_count)
        let usedBytes = max(0, (appPages + wiredPages + compressedPages) * pageSize)
        let usedGB = usedBytes / 1_073_741_824.0
        let percent = totalBytes > 0 ? min(max((usedBytes / totalBytes) * 100.0, 0), 100) : 0
        return (usedGB, totalGB, percent)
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

        return BatterySnapshot(
            percentage: pct,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            timeRemainingMinutes: validMinutes
        )
    }
}
