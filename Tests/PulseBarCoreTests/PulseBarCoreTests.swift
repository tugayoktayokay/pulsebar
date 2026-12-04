import XCTest
@testable import PulseBarCore

final class PulseBarCoreTests: XCTestCase {
    func testParseLsofOutputDeduplicatesAndSorts() {
        let sample = """
        COMMAND     PID           USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
        node       1234 tugayoktayokay   23u  IPv4 0x1234567890      0t0  TCP 127.0.0.1:3000 (LISTEN)
        node       1234 tugayoktayokay   24u  IPv6 0x1234567891      0t0  TCP [::1]:3000 (LISTEN)
        python3    5678 tugayoktayokay   10u  IPv4 0x1234567892      0t0  TCP *:8000 (LISTEN)
        My\\x20App  9999 tugayoktayokay   12u  IPv4 0x1234567893      0t0  TCP 127.0.0.1:5173 (LISTEN)
        brokenline
        """

        let ports = PortScanner.parseLsofOutput(sample)
        XCTAssertEqual(ports.count, 3)
        XCTAssertEqual(ports[0].port, 3000)
        XCTAssertEqual(ports[0].processName, "node")
        XCTAssertEqual(ports[1].port, 5173)
        XCTAssertEqual(ports[1].processName, "My App")
        XCTAssertEqual(ports[2].port, 8000)
        XCTAssertEqual(ports[2].pid, 5678)
    }

    func testSystemMetricsSamplerReturnsValidMemoryAndDisk() {
        let sampler = SystemMetricsSampler()
        let snap = sampler.sample()
        XCTAssertGreaterThan(snap.memoryTotalGB, 1.0)
        XCTAssertGreaterThan(snap.memoryUsedGB, 0.1)
        XCTAssertGreaterThan(snap.memoryBreakdown.appGB + snap.memoryBreakdown.wiredGB, 0.05)
        XCTAssertGreaterThan(snap.diskTotalGB, 1.0)
        XCTAssertGreaterThan(snap.coreCount, 0)
        XCTAssertGreaterThan(snap.uptimeSeconds, 0)
    }

    func testProcessMonitorParsesAndSortsMemoryAndCPU() {
        let sample = """
          101  12.5 524288 tugay /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
          202  85.0 131072 tugay /usr/local/bin/node
          303   0.4 1048576 tugay /opt/homebrew/bin/llama-server
          bad line
        """

        let byMem = ProcessMonitor.parsePsOutput(sample, sortBy: .memory, limit: 10)
        XCTAssertEqual(byMem.count, 3)
        XCTAssertEqual(byMem[0].pid, 303)
        XCTAssertEqual(byMem[0].name, "llama-server")
        XCTAssertEqual(byMem[0].memoryMB, 1024.0, accuracy: 0.1)
        XCTAssertEqual(byMem[1].name, "Google Chrome")

        let byCPU = ProcessMonitor.parsePsOutput(sample, sortBy: .cpu, limit: 2)
        XCTAssertEqual(byCPU.count, 2)
        XCTAssertEqual(byCPU[0].pid, 202)
        XCTAssertEqual(byCPU[0].cpuPercent, 85.0, accuracy: 0.01)
    }

    func testNetworkThroughputFormatting() {
        XCTAssertEqual(NetworkThroughput.formatSpeed(0), "0 KB/s")
        XCTAssertEqual(NetworkThroughput.formatSpeed(512 * 1024), "512 KB/s")
        XCTAssertEqual(NetworkThroughput.formatSpeed(2.5 * 1_048_576), "2.5 MB/s")
    }

    func testAwakeControllerStartStopAndExpiration() {
        let ctrl = AwakeController()
        XCTAssertFalse(ctrl.isActive)
        XCTAssertTrue(ctrl.start(duration: .minutes30, allowDisplaySleep: true))
        XCTAssertTrue(ctrl.isActive)
        XCTAssertTrue(ctrl.allowDisplaySleep)
        XCTAssertNotNil(ctrl.remainingFormatted())

        XCTAssertTrue(ctrl.start(duration: .hours1, allowDisplaySleep: false))
        XCTAssertTrue(ctrl.isActive)
        XCTAssertFalse(ctrl.allowDisplaySleep)

        let future = Date().addingTimeInterval(7200)
        XCTAssertTrue(ctrl.checkExpiration(now: future))
        XCTAssertFalse(ctrl.isActive)
    }

    func testSettingsStoreRoundTrip() {
        let suite = UserDefaults(suiteName: "PulseBarCoreTests.\(UUID().uuidString)")!
        let store = SettingsStore(defaults: suite)
        var settings = PulseBarSettings()
        settings.language = .tr
        settings.refreshInterval = .eco
        settings.awakeAllowDisplaySleep = false
        settings.awakeAutoStart = true
        settings.awakeStopOnLowBattery = false
        settings.hosts = [MonitoredHost(name: "Pi", host: "raspberrypi.local", port: 22)]
        store.save(settings)

        let loaded = store.load()
        XCTAssertEqual(loaded, settings)
    }
}
