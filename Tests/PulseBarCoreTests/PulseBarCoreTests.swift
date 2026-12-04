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
        XCTAssertGreaterThan(snap.diskTotalGB, 1.0)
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
