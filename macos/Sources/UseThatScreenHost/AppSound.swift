import AppKit
import CoreAudio
import os
import UseThatScreenProtocol

/// Which device shows each app, judged by the largest window: that is where its sound goes.
struct SoundHomes {
    private(set) var display: [pid_t: CGDirectDisplayID] = [:]

    /// `windows` are the visible ones. An app without any, minimized or on another space, stays where it was.
    mutating func update(windows: [(pid: pid_t, frame: CGRect)], displays: [CGDirectDisplayID: CGRect]) {
        display = display.filter { displays[$0.value] != nil }
        var areas: [pid_t: [CGDirectDisplayID?: CGFloat]] = [:]
        for w in windows {
            let place = displays.first { $0.value.contains(CGPoint(x: w.frame.midX, y: w.frame.midY)) }?.key
            areas[w.pid, default: [:]][place, default: 0] = max(areas[w.pid]?[place] ?? 0, w.frame.width * w.frame.height)
        }
        for (pid, places) in areas {
            guard let largest = places.max(by: { $0.value < $1.value }) else { continue }
            // Windows of about the same size must not send the sound back and forth.
            if let now = display[pid], (places[now] ?? 0) >= largest.value * 0.9 { continue }
            display[pid] = largest.key
        }
    }

    mutating func forget(where gone: (pid_t) -> Bool) {
        display = display.filter { !gone($0.key) }
    }
}

/// Plays each app's sound on the device that shows its window, and silences it on this Mac. Sound of
/// other apps stays on the Mac. While this is off, devices play all of the Mac's sound.
public final class AppSound {
    typealias Sink = (SoundEvent) -> Void
    enum SoundEvent { case format(AudioConfig), samples(AudioData) }

    public static let shared = AppSound()
    static let system = AudioObjectID(kAudioObjectSystemObject)
    /// A pause shorter than this keeps the sound on the device, so playing on starts there at once.
    private static let quietBeforeStop = 5.0

    private let queue = DispatchQueue(label: "usethatscreen.appsound", qos: .userInitiated)
    private let enabled = OSAllocatedUnfairLock(initialState: false)
    private var sinks: [CGDirectDisplayID: (owner: ObjectIdentifier, send: Sink)] = [:]
    private var taps: [CGDirectDisplayID: Tap] = [:]
    private var homes = SoundHomes()
    private var lastPlayed: [CGDirectDisplayID: Double] = [:]
    private var retryAfter: [CGDirectDisplayID: Double] = [:]
    private var timer: DispatchSourceTimer?
    private var watched = Set<AudioObjectID>()
    private lazy var onChange: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.update() }

    private init() {}

    public var isOn: Bool { enabled.withLock { $0 } }

    public func setOn(_ on: Bool) {
        enabled.withLock { $0 = on }
        queue.async {
            self.run()
            // The capture of all sound, which plays again now, is always 48 kHz.
            if !on { for s in self.sinks.values { s.send(.format(AudioConfig(sampleRate: 48_000, channels: 2, codec: 0))) } }
        }
    }

    /// macOS said no to recording sound, so apps would only fall silent.
    public static var isDenied: Bool {
        typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
        guard let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_NOW),
              let f = dlsym(tcc, "TCCAccessPreflight") else { return false }
        return unsafeBitCast(f, to: Preflight.self)("kTCCServiceAudioCapture" as CFString, nil) == 1
    }

    func register(_ display: CGDirectDisplayID, owner: AnyObject, _ send: @escaping Sink) {
        let id = ObjectIdentifier(owner)
        queue.async {
            self.taps.removeValue(forKey: display)?.stop()
            self.sinks[display] = (id, send)
            self.run()
        }
    }

    func unregister(owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        queue.async {
            for (display, sink) in self.sinks where sink.owner == id {
                self.sinks[display] = nil
                self.taps.removeValue(forKey: display)?.stop()
            }
            self.run()
        }
    }

    // MARK: - On the queue

    /// Watches windows and sound only while it is on and a device is there to play it.
    private func run() {
        if isOn, !sinks.isEmpty {
            if timer == nil {
                CoreAudioValue.listen(Self.system, kAudioHardwarePropertyProcessObjectList, queue, onChange)
                CoreAudioValue.listen(Self.system, kAudioHardwarePropertyDefaultOutputDevice, queue, onChange)
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now() + 0.3, repeating: 0.3, leeway: .milliseconds(50))
                t.setEventHandler { [weak self] in self?.update() }
                t.resume()
                timer = t
            }
            update()
        } else if timer != nil {
            timer?.cancel()
            timer = nil
            CoreAudioValue.unlisten(Self.system, kAudioHardwarePropertyProcessObjectList, queue, onChange)
            CoreAudioValue.unlisten(Self.system, kAudioHardwarePropertyDefaultOutputDevice, queue, onChange)
            for p in watched { CoreAudioValue.unlisten(p, kAudioProcessPropertyIsRunningOutput, queue, onChange) }
            watched = []
            for t in taps.values { t.stop() }
            taps = [:]
            homes = SoundHomes()
            Log.info("app sound: off")
        }
    }

    private func update() {
        guard timer != nil else { return }
        let now = CACurrentMediaTime()
        homes.forget { kill($0, 0) != 0 && errno == ESRCH }
        homes.update(windows: Self.windows(), displays: Dictionary(uniqueKeysWithValues: sinks.keys.map { ($0, CGDisplayBounds($0)) }))

        // A process is named as soon as it gets ready to play, so most sound is moved before it starts.
        let processes = CoreAudioValue.ids(Self.system, kAudioHardwarePropertyProcessObjectList)
        for p in processes where !watched.contains(p) { CoreAudioValue.listen(p, kAudioProcessPropertyIsRunningOutput, queue, onChange) }
        watched = Set(processes)
        var wanted: [CGDirectDisplayID: [AudioObjectID]] = [:]
        if !homes.display.isEmpty, !Self.isDenied {
            for p in processes {
                guard let display = home(of: pid_t(bitPattern: CoreAudioValue.u32(p, kAudioProcessPropertyPID))) else { continue }
                wanted[display, default: []].append(p)
                if CoreAudioValue.u32(p, kAudioProcessPropertyIsRunningOutput) != 0 { lastPlayed[display] = now }
            }
        }
        wanted = wanted.filter { now - (lastPlayed[$0.key] ?? -.infinity) < Self.quietBeforeStop }.mapValues { $0.sorted() }

        let output = CoreAudioValue.ids(Self.system, kAudioHardwarePropertyDefaultOutputDevice).first
            .map { CoreAudioValue.string($0, kAudioDevicePropertyDeviceUID) } ?? ""
        for (display, tap) in taps {
            if tap.output == output, let w = wanted[display], tap.setProcesses(w) { continue }
            tap.stop()
            taps[display] = nil
            Log.info("app sound: stopped on display \(display)")
        }
        for (display, processes) in wanted where taps[display] == nil && now >= (retryAfter[display] ?? 0) {
            guard let sink = sinks[display]?.send else { continue }
            taps[display] = Tap(processes: processes, output: output, sink: sink)
            if taps[display] == nil { retryAfter[display] = now + 5 }
            Log.info("app sound: \(taps[display] == nil ? "could not start" : "playing") on display \(display)")
        }
    }

    private static func windows() -> [(pid: pid_t, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let b = w[kCGWindowBounds as String], let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { return nil }
            return (pid, r)
        }
    }

    /// The device that shows the app a process plays for. Browsers play through helper processes:
    /// Chrome's is its child, Safari's is started by the system on Safari's behalf.
    private func home(of pid: pid_t) -> CGDirectDisplayID? {
        guard pid > 0, pid != getpid() else { return nil }
        var p = pid, steps = 0
        while p > 1, steps < 8 {
            if let d = homes.display[p] { return d }
            var info = proc_bsdinfo()
            guard proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { break }
            p = pid_t(info.pbi_ppid)
            steps += 1
        }
        return Self.responsible.flatMap { homes.display[$0(pid)] }
    }

    private static let responsible: (@convention(c) (pid_t) -> pid_t)? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
            .map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }
}

/// Reads the mixed sound of some processes; macOS keeps them silent for as long as it is read.
private final class Tap {
    private var processes: [AudioObjectID]
    private let description: CATapDescription
    let output: String
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var reader: AudioDeviceIOProcID?

    init?(processes: [AudioObjectID], output: String, sink: @escaping AppSound.Sink) {
        self.processes = processes
        self.output = output
        description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        description.name = "Use That Screen"
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return nil }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Use That Screen", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output, kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr else { stop(); return nil }
        // Smaller steps than the usual 512 frames reach the device about 5 ms sooner.
        CoreAudioValue.set(device, kAudioDevicePropertyBufferFrameSize, UInt32(256))
        let rate = CoreAudioValue.double(device, kAudioDevicePropertyNominalSampleRate)
        sink(.format(AudioConfig(sampleRate: UInt32(rate), channels: 2, codec: 0)))
        let made = AudioDeviceCreateIOProcIDWithBlock(&reader, device, DispatchQueue(label: "usethatscreen.appsound.reader", qos: .userInteractive)) { _, input, time, _, _ in
            // The output device's own inputs, if any, come before the tap.
            guard let b = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).last,
                  b.mNumberChannels == 2, let p = b.mData?.assumingMemoryBound(to: Float.self) else { return }
            var pcm = Data(count: Int(b.mDataByteSize) / 2)
            pcm.withUnsafeMutableBytes { raw in
                let out = raw.bindMemory(to: Int16.self)
                for i in out.indices { out[i] = Int16(max(-1, min(1, p[i])) * 32767) }
            }
            sink(.samples(AudioData(ptsUs: AudioConvertHostTimeToNanos(time.pointee.mHostTime) / 1000, samples: pcm)))
        }
        guard made == noErr, AudioDeviceStart(device, reader) == noErr else { stop(); return nil }
    }

    /// Changes whose sound is read without a gap; false if macOS did not take it.
    func setProcesses(_ new: [AudioObjectID]) -> Bool {
        guard new != processes else { return true }
        description.processes = new
        guard CoreAudioValue.set(tap, kAudioTapPropertyDescription, description) else { return false }
        processes = new
        return true
    }

    func stop() {
        if let reader { AudioDeviceStop(device, reader); AudioDeviceDestroyIOProcID(device, reader) }
        reader = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device); device = AudioObjectID(kAudioObjectUnknown) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap); tap = AudioObjectID(kAudioObjectUnknown) }
    }
}

private enum CoreAudioValue {
    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    static func ids(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> [AudioObjectID] {
        var a = address(s), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(o, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var v = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr else { return [] }
        return Array(v.prefix(Int(n) / 4))
    }
    static func u32(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32 {
        var a = address(s), v: UInt32 = 0, n: UInt32 = 4
        AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v)
        return v
    }
    static func double(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> Double {
        var a = address(s), v = 48_000.0, n: UInt32 = 8
        AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v)
        return v
    }
    static func string(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> String {
        var a = address(s), v: Unmanaged<CFString>?, n = UInt32(MemoryLayout<UnsafeRawPointer>.size)
        guard AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr else { return "" }
        return v?.takeRetainedValue() as String? ?? ""
    }
    static func set(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ value: UInt32) {
        var a = address(s), v = value
        AudioObjectSetPropertyData(o, &a, 0, nil, 4, &v)
    }
    static func set(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ value: AnyObject) -> Bool {
        var a = address(s), v = Unmanaged.passUnretained(value)
        return AudioObjectSetPropertyData(o, &a, 0, nil, UInt32(MemoryLayout<UnsafeRawPointer>.size), &v) == noErr
    }
    static func listen(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ q: DispatchQueue, _ f: @escaping AudioObjectPropertyListenerBlock) {
        var a = address(s)
        AudioObjectAddPropertyListenerBlock(o, &a, q, f)
    }
    static func unlisten(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ q: DispatchQueue, _ f: @escaping AudioObjectPropertyListenerBlock) {
        var a = address(s)
        AudioObjectRemovePropertyListenerBlock(o, &a, q, f)
    }
}
