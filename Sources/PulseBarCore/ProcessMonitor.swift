import Foundation
import Darwin

public enum ProcessSortMode: String, CaseIterable, Sendable {
    case memory
    case cpu
}

public struct RunningProcess: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double
    public let memoryMB: Double
    public let user: String

    public init(pid: Int32, name: String, cpuPercent: Double, memoryMB: Double, user: String) {
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryMB = memoryMB
        self.user = user
    }

    public var formattedMemory: String {
        if memoryMB >= 1024 {
            return String(format: "%.2f GB", memoryMB / 1024.0)
        }
        return String(format: "%.0f MB", memoryMB)
    }

    public var formattedCPU: String {
        if cpuPercent >= 10 {
            return String(format: "%.0f%%", cpuPercent)
        }
        return String(format: "%.1f%%", cpuPercent)
    }
}

/// Lightweight on-demand process snapshot reader (invoked only while popover is open).
public enum ProcessMonitor {
    public static func scanTopProcesses(sortBy: ProcessSortMode = .memory, limit: Int = 25) -> [RunningProcess] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Arco", "pid=,pcpu=,rss=,user=,comm="]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else { return [] }
        return parsePsOutput(output, sortBy: sortBy, limit: limit)
    }

    public static func parsePsOutput(
        _ output: String,
        sortBy: ProcessSortMode = .memory,
        limit: Int = 25
    ) -> [RunningProcess] {
        var results: [RunningProcess] = []
        results.reserveCapacity(128)

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            // Format: "<pid> <pcpu> <rss_kb> <user> <comm...>"
            let fields = splitFirstFields(trimmed, count: 4)
            guard fields.count == 5,
                  let pid = Int32(fields[0]),
                  pid > 0,
                  let cpu = Double(fields[1].replacingOccurrences(of: ",", with: ".")),
                  let rssKB = Double(fields[2])
            else { continue }

            let user = fields[3]
            let rawComm = fields[4].trimmingCharacters(in: .whitespaces)
            guard !rawComm.isEmpty else { continue }

            let cleanName = extractProcessName(from: rawComm)
            let memoryMB = rssKB / 1024.0

            results.append(RunningProcess(
                pid: pid,
                name: cleanName,
                cpuPercent: max(0, cpu),
                memoryMB: max(0, memoryMB),
                user: user
            ))
        }

        switch sortBy {
        case .memory:
            results.sort {
                if $0.memoryMB != $1.memoryMB { return $0.memoryMB > $1.memoryMB }
                return $0.cpuPercent > $1.cpuPercent
            }
        case .cpu:
            results.sort {
                if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
                return $0.memoryMB > $1.memoryMB
            }
        }

        if limit > 0 && results.count > limit {
            return Array(results.prefix(limit))
        }
        return results
    }

    @discardableResult
    public static func killProcess(pid: Int32, force: Bool = false) -> Bool {
        guard pid > 0, pid != getpid() else { return false }
        let signal: Int32 = force ? SIGKILL : SIGTERM
        return Darwin.kill(pid, signal) == 0
    }

    private static func splitFirstFields(_ line: String, count: Int) -> [String] {
        var fields: [String] = []
        fields.reserveCapacity(count + 1)
        var idx = line.startIndex

        for _ in 0..<count {
            while idx < line.endIndex && line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            guard idx < line.endIndex else { return fields }
            let start = idx
            while idx < line.endIndex && !line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            fields.append(String(line[start..<idx]))
        }

        while idx < line.endIndex && line[idx].isWhitespace {
            idx = line.index(after: idx)
        }
        if idx < line.endIndex {
            fields.append(String(line[idx..<line.endIndex]))
        }
        return fields
    }

    private static func extractProcessName(from comm: String) -> String {
        // If full path like "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        // extract the basename cleanly.
        if comm.contains("/") {
            let last = (comm as NSString).lastPathComponent
            if !last.isEmpty { return last }
        }
        return comm
    }
}
