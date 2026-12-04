import Foundation
import Darwin

public struct MonitoredHost: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var host: String
    public var port: Int

    public init(id: UUID = UUID(), name: String, host: String, port: Int = 22) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }
}

public struct HostProbeResult: Equatable, Sendable {
    public let hostID: UUID
    public let reachable: Bool
    public let latencyMs: Int?

    public init(hostID: UUID, reachable: Bool, latencyMs: Int?) {
        self.hostID = hostID
        self.reachable = reachable
        self.latencyMs = latencyMs
    }
}

/// Ultra-fast non-blocking TCP connect probe (no subprocesses, ~0 overhead).
public enum HostMonitor {
    public static func probe(host: MonitoredHost, timeoutSec: Double = 0.8) -> HostProbeResult {
        let start = CFAbsoluteTimeGetCurrent()
        let ok = tcpConnect(host: host.host, port: UInt16(clamping: host.port), timeoutSec: timeoutSec)
        let elapsedMs = Int((CFAbsoluteTimeGetCurrent() - start) * 1000.0)
        return HostProbeResult(hostID: host.id, reachable: ok, latencyMs: ok ? max(1, elapsedMs) : nil)
    }

    private static func tcpConnect(host: String, port: UInt16, timeoutSec: Double) -> Bool {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        hints.ai_family = AF_UNSPEC

        var res: UnsafeMutablePointer<addrinfo>?
        let portStr = String(port)
        guard getaddrinfo(host, portStr, &hints, &res) == 0, let firstAddr = res else {
            return false
        }
        defer { freeaddrinfo(res) }

        var ptr: UnsafeMutablePointer<addrinfo>? = firstAddr
        while let addr = ptr {
            let sock = socket(addr.pointee.ai_family, addr.pointee.ai_socktype, addr.pointee.ai_protocol)
            if sock >= 0 {
                defer { close(sock) }
                let flags = fcntl(sock, F_GETFL, 0)
                _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

                let conn = connect(sock, addr.pointee.ai_addr, addr.pointee.ai_addrlen)
                if conn == 0 {
                    return true
                }
                if errno == EINPROGRESS {
                    var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
                    let pollRes = poll(&pfd, 1, Int32(timeoutSec * 1000.0))
                    if pollRes > 0 {
                        var soError: Int32 = 0
                        var len = socklen_t(MemoryLayout<Int32>.size)
                        if getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 && soError == 0 {
                            return true
                        }
                    }
                }
            }
            ptr = addr.pointee.ai_next
        }
        return false
    }
}
