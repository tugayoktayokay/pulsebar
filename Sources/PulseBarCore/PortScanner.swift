import Foundation
import Darwin

public struct ListeningPort: Identifiable, Equatable, Hashable, Sendable {
    public let pid: Int32
    public let processName: String
    public let port: Int
    public let address: String

    public var id: String { "\(pid):\(port)" }

    public var localhostURL: URL? {
        URL(string: "http://localhost:\(port)")
    }

    public init(pid: Int32, processName: String, port: Int, address: String) {
        self.pid = pid
        self.processName = processName
        self.port = port
        self.address = address
    }
}

public enum PortScanner {
    /// Parses `lsof -iTCP -sTCP:LISTEN -P -n` stdout into deduplicated ListeningPort rows.
    public static func parseLsofOutput(_ output: String) -> [ListeningPort] {
        var seen = Set<String>()
        var results: [ListeningPort] = []

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("COMMAND") { continue }

            // Split whitespace-delimited columns: COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME (LISTEN)
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 9 else { continue }

            let command = parts[0].replacingOccurrences(of: "\\x20", with: " ")
            guard let pid = Int32(parts[1]) else { continue }

            // Find token containing ":<port>" before "(LISTEN)"
            var nameToken: String?
            for token in parts.dropFirst(7) {
                if token == "(LISTEN)" { break }
                if token.contains(":") {
                    nameToken = token
                }
            }
            guard let endpoint = nameToken,
                  let colonIdx = endpoint.lastIndex(of: ":") else { continue }

            let address = String(endpoint[..<colonIdx])
            let portStr = String(endpoint[endpoint.index(after: colonIdx)...])
            guard let port = Int(portStr), port > 0 && port <= 65535 else { continue }

            let key = "\(pid):\(port)"
            if seen.insert(key).inserted {
                results.append(ListeningPort(pid: pid, processName: command, port: port, address: address))
            }
        }

        return results.sorted { lhs, rhs in
            if lhs.port != rhs.port { return lhs.port < rhs.port }
            return lhs.pid < rhs.pid
        }
    }

    /// Runs `lsof` on demand (never in background idle loop).
    public static func scanListeningPorts() -> [ListeningPort] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-iTCP", "-sTCP:LISTEN", "-P", "-n"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else { return [] }
        return parseLsofOutput(output)
    }

    /// Gracefully terminates a process (SIGTERM), or forcefully (SIGKILL).
    @discardableResult
    public static func killProcess(pid: Int32, force: Bool = false) -> Bool {
        guard pid > 1 else { return false }
        return Darwin.kill(pid, force ? SIGKILL : SIGTERM) == 0
    }
}
