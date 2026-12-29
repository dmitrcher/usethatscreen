import XCTest
import Foundation
@testable import UseThatScreenHost

final class DiscoveryTests: XCTestCase {
    func testDeviceListWithMissingSerialAndWindowsLineEndings() {
        let output = "List of devices attached\r\n"
            + "(no serial number) device product:9469X_RU model:9469X transport_id:1\r\n"
            + "(no serial number) unauthorized transport_id:2\r\n"
            + "R58N12345 device model:SM_T870 transport_id:3\r\n"
            + "emulator-5554 offline\r\n0123 device\r\n\r\n"
        let devices = Adb.parseDevices(output)
        XCTAssertEqual(devices.map(\.serial), ["(no serial number)", "R58N12345", "0123"])
        XCTAssertEqual(devices.map(\.model), ["9469X", "SM_T870", nil])
    }

    private let phone = """
        List of devices attached
        192.168.1.20:5555      device product:p model:Phone device:d transport_id:3
        ABC123                 device usb:1048576X product:p model:Phone device:d transport_id:1
        adb-ABC123-XyZ12._adb-tls-connect._tcp device product:p model:Phone device:d transport_id:2
        """

    func testWirelessDebuggingIsNotUSB() {
        XCTAssertEqual(Adb.parseDevices(phone).map(\.isWireless), [true, false, true])
        XCTAssertEqual(Adb.hardwareSerial(fromServiceName: "adb-ABC123-XyZ12._adb-tls-connect._tcp"), "ABC123")
        XCTAssertEqual(Adb.hardwareSerial(fromServiceName: "adb-A-B-XyZ12._adb-tls-connect._tcp"), "A-B")
        XCTAssertNil(Adb.hardwareSerial(fromServiceName: "192.168.1.20:5555"))
        for cable in ["R58N12345", "emulator-5554", Adb.noSerial] { XCTAssertFalse(Adb.isWirelessSerial(cable), cable) }
    }

    func testCableWinsOverWirelessEntriesOfTheSameDevice() {
        let serials = ["192.168.1.20:5555": "ABC123", "adb-ABC123-XyZ12._adb-tls-connect._tcp": "ABC123"]
        let all = Adb.parseDevices(phone)
        let pick = { (d: [UsbDevice]) in Adb.preferred(d) { serials[$0.serial] }.map(\.serial) }
        XCTAssertEqual(pick(all), ["ABC123"])
        XCTAssertEqual(pick(all.filter(\.isWireless)), ["192.168.1.20:5555"])
        // Another device of the same model stays listed, also when its serial is unknown.
        let other = UsbDevice(serial: "192.168.1.30:5555", model: "Phone", isWireless: true)
        XCTAssertEqual(pick(all + [other]), ["ABC123", other.serial])
    }

    func testIncompleteLinesAreIgnored() {
        for output in ["", "\n\n", "List of devices attached", "serial", "(no serial number)", "(no serial number) offline"] {
            XCTAssertTrue(Adb.parseDevices(output).isEmpty, output)
        }
    }

    func testForwardAndCleanupUseExplicitDeviceSelection() {
        for command in [["forward", "tcp:0", "tcp:47820"], ["forward", "--remove", "tcp:12345"]] {
            XCTAssertEqual(Adb.targeted(serial: Adb.noSerial, arguments: command), ["-d"] + command)
            XCTAssertEqual(Adb.targeted(serial: "R58N12345", arguments: command), ["-s", "R58N12345"] + command)
        }
    }

    func testCommandTimeoutDoesNotPreventNextCommand() {
        let adb = Adb(path: "/bin/sleep")!
        let start = Date()
        XCTAssertNil(adb.run(["30"], timeout: 0.1))
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
        XCTAssertEqual(adb.run(["0"]), "")
    }

    func testCommandDrainsOutputAndReportsFailure() {
        let adb = Adb(path: "/bin/sh")!
        XCTAssertEqual(adb.run(["-c", "printf 12345"]), "12345")
        XCTAssertEqual(adb.run(["-c", "printf '%0100000d' 0; printf '%0100000d' 0 >&2"])?.count, 100000)
        XCTAssertNil(adb.run(["-c", "printf failed >&2; exit 1"]))
    }

    func testParsesAddressesWithoutLoopback() {
        let out = """
        1: lo    inet 127.0.0.1/8 scope host lo
        1: lo    inet6 ::1/128 scope host
        30: wlan0    inet 192.168.1.20/24 brd 192.168.1.255 scope global wlan0
        30: wlan0    inet6 fe80::1c2d:3eff:fe4f:5a6b/64 scope link
        """
        XCTAssertEqual(Adb.parseAddresses(out), ["192.168.1.20", "fe80::1c2d:3eff:fe4f:5a6b"])
    }
}
