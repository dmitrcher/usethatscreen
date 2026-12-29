// Shows a macOS bug: a new virtual display can get the unit number of one still in use, and
// ScreenCaptureKit then captures the wrong one of the two. Needs Screen Recording permission.
// Two displays of different shapes appear for a few seconds.
//
//   swiftc -import-objc-header macos/Sources/CVirtualDisplay/include/CVirtualDisplay.h \
//     tools/display-unit-bug.swift -o /tmp/unit-bug && /tmp/unit-bug
import AppKit
import ScreenCaptureKit

final class FirstFrame: NSObject, SCStreamOutput {
    var done: ((CGRect) -> Void)?
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              info[.status] as? Int == SCFrameStatus.complete.rawValue, let rect = info[.screenRect] else { return }
        done?(CGRect(dictionaryRepresentation: rect as! CFDictionary)!)
        done = nil
    }
}

/// The part of the desktop a stream made for `display` really shows.
func captured(_ display: SCDisplay) async throws -> CGRect? {
    let config = SCStreamConfiguration()
    (config.width, config.height) = (display.width, display.height)
    let output = FirstFrame()
    let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: nil)
    try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: .main)
    var rect: CGRect?
    output.done = { rect = $0 }
    try await stream.startCapture()
    for _ in 0..<40 where rect == nil { try await Task.sleep(nanoseconds: 50_000_000) }
    try await stream.stopCapture()
    return rect
}

func makeDisplay(_ name: String, serial: UInt32, width: UInt, height: UInt) async throws -> CGVirtualDisplay {
    let desc = CGVirtualDisplayDescriptor()
    desc.queue = .main
    desc.name = name
    (desc.maxPixelsWide, desc.maxPixelsHigh) = (4000, 4000)
    desc.sizeInMillimeters = CGSize(width: Double(width) / 4, height: Double(height) / 4)
    (desc.vendorID, desc.productID, desc.serialNum) = (0xE4A2, 1, serial)
    let display = CGVirtualDisplay(descriptor: desc)!
    let settings = CGVirtualDisplaySettings()
    settings.modes = [CGVirtualDisplayMode(width: width, height: height, refreshRate: 60)]
    _ = display.apply(settings)
    try await Task.sleep(nanoseconds: 1_000_000_000)
    return display
}

@MainActor func report(_ title: String, _ displays: [(String, CGVirtualDisplay)]) async throws {
    print(title)
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    for (name, display) in displays {
        guard let sc = content.displays.first(where: { $0.displayID == display.displayID }) else { print("  \(name): not found"); continue }
        let rect = try await captured(sc), own = CGDisplayBounds(display.displayID)
        let right = rect.map { abs($0.midX - own.midX) < 2 && abs($0.midY - own.midY) < 2 }
        print("  \(name): unit \(CGDisplayUnitNumber(display.displayID)), capture shows \(right == nil ? "nothing" : right! ? "itself" : "THE WRONG DISPLAY")")
    }
}

Task { @MainActor in
    do {
        var a: CGVirtualDisplay? = try await makeDisplay("A", serial: 1, width: 1200, height: 500)
        let b = try await makeDisplay("B", serial: 2, width: 1000, height: 600)
        try await report("Two new displays:", [("A", a!), ("B", b)])
        a = nil
        try await Task.sleep(nanoseconds: 700_000_000)
        a = try await makeDisplay("A", serial: 1, width: 1200, height: 500)
        try await report("After A went away and came back:", [("A", a!), ("B", b)])
        exit(0)
    } catch {
        print("failed: \(error.localizedDescription)")
        exit(1)
    }
}
NSApplication.shared.run()
