import CoreMedia
import CoreVideo
import UseThatScreenProtocol
import Foundation
import VideoToolbox

public enum EncoderError: Error, CustomStringConvertible {
    case create(OSStatus)

    public var description: String {
        switch self {
        case .create(let s): return "VTCompressionSessionCreate failed (\(s))"
        }
    }
}

/// Low-latency H.264/HEVC encoder producing Annex-B access units with in-band parameter sets on keyframes.
public final class VideoEncoder {
    public struct Output {
        public let accessUnit: Data
        public let keyframe: Bool
        public let pts: CMTime
    }

    public let codec: Codec
    public let width: Int
    public let height: Int
    public private(set) var isHardware = false
    public private(set) var usesLowLatency = false
    private var session: VTCompressionSession?
    /// How much faster than real time the session's own timeline runs.
    private let timelineRate: Int32
    private var timeline: EncoderTimeline
    private let onOutput: (Output) -> Void
    private let onDrop: () -> Void

    // Keep burst limits on network links. Above 4K60, rate control can stall high-refresh USB streams.
    static func useStandardRateControl(codec: Codec, width: Int, height: Int, fps: Int, link: Link?) -> Bool {
        codec == .hevc && (link == .loopback || link == .usbAccessory) && width * height * fps > 3840 * 2160 * 60
    }

    /// - Parameters:
    ///   - onOutput: called on a VideoToolbox thread, in submission order.
    ///   - onDrop: called when a submitted frame produced no output.
    public init(codec: Codec, width: Int, height: Int, fps: Int, bitrateKbps: Int, link: Link? = nil,
                profile: StreamProfile = StreamProfile(),
                onOutput: @escaping (Output) -> Void, onDrop: @escaping () -> Void) throws {
        self.codec = codec
        self.width = width
        self.height = height
        self.onOutput = onOutput
        self.onDrop = onDrop

        let codecType = codec == .hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264
        let attempts: [[CFString: Any]] = [
            [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true,
             kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true],
            [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true],
            [:],
        ]
        var status: OSStatus = -1
        var hardwareRequired = false
        let mode = profile.encoderMode(codec: codec, width: width, height: height, fps: fps, link: link)
        #if arch(arm64)
        let rate = profile.doubleRate && !mode.lowLatency ? 2 : 1
        #else
        let rate = 1
        #endif
        timelineRate = Int32(rate)
        timeline = EncoderTimeline(fps: fps)
        for spec in attempts.dropFirst(mode.lowLatency ? 0 : 1) {
            var s: VTCompressionSession?
            status = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height),
                                                codecType: codecType, encoderSpecification: spec as CFDictionary,
                                                imageBufferAttributes: nil, compressedDataAllocator: nil,
                                                outputCallback: nil, refcon: nil, compressionSessionOut: &s)
            if status == noErr, let s {
                session = s
                hardwareRequired = spec[kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder] != nil
                usesLowLatency = spec[kVTVideoEncoderSpecification_EnableLowLatencyRateControl] != nil
                Log.debug("encoder spec \(spec.keys.map { $0 as String }) ok")
                break
            }
        }
        guard let session else { throw EncoderError.create(status) }
        // Frames get timestamps `rate` times closer together; rates per second grow to match, so the real bitrate stays.
        let sessionFps = fps * rate, sessionBps = bitrateKbps * 1000 * rate

        func set(_ key: CFString, _ value: Any) {
            let st = VTSessionSetProperty(session, key: key, value: value as CFTypeRef)
            if st != noErr { Log.debug("VTSessionSetProperty \(key) failed: \(st)") }
        }
        set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue!)
        set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse!)
        set(kVTCompressionPropertyKey_ProfileLevel,
            codec == .hevc ? kVTProfileLevel_HEVC_Main_AutoLevel : kVTProfileLevel_H264_High_AutoLevel)
        if codec == .h264 { set(kVTCompressionPropertyKey_H264EntropyMode, kVTH264EntropyMode_CABAC) }
        set(kVTCompressionPropertyKey_ExpectedFrameRate, sessionFps)
        // Keyframes come on demand (new stream, KEYFRAME_REQ); a periodic one bounds recovery time.
        set(kVTCompressionPropertyKey_MaxKeyFrameInterval, fps * 30)
        set(kVTCompressionPropertyKey_AverageBitRate, sessionBps)
        if mode.capped {
            let bytesPerSecond = sessionBps / 8
            set(kVTCompressionPropertyKey_DataRateLimits, [bytesPerSecond * 3 / 2, 1] as CFArray)
        }
        set(kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality, kCFBooleanTrue!)
        set(kVTCompressionPropertyKey_MaximizePowerEfficiency, kCFBooleanFalse!)

        var hw: CFBoolean?
        let hwStatus = withUnsafeMutablePointer(to: &hw) {
            VTSessionCopyProperty(session, key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder,
                                  allocator: nil, valueOut: $0)
        }
        isHardware = hardwareRequired || (hwStatus == noErr && hw == kCFBooleanTrue)
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    deinit {
        invalidate()
    }

    public func invalidate() {
        if let session {
            VTCompressionSessionInvalidate(session)
            self.session = nil
        }
    }

    public func encode(_ pixelBuffer: CVPixelBuffer, pts: CMTime, forceKeyframe: Bool) {
        guard let session else { onDrop(); return }
        let props: CFDictionary? = forceKeyframe ? [kVTEncodeFrameOptionKey_ForceKeyFrame: kCFBooleanTrue!] as CFDictionary : nil
        let codec = self.codec
        let onOutput = self.onOutput
        let onDrop = self.onDrop
        let clock = timeline.advance(to: pts)
        let sessionPTS = CMTime(value: clock.value, timescale: clock.timescale * timelineRate)
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: pixelBuffer, presentationTimeStamp: sessionPTS,
                                                     duration: .invalid, frameProperties: props, infoFlagsOut: nil) {
            status, _, sample in
            guard status == noErr, let sample, let au = Self.annexB(sample, codec: codec) else {
                if status != noErr { Log.error("encode failed: \(status)") }
                onDrop()
                return
            }
            onOutput(Output(accessUnit: au.data, keyframe: au.keyframe, pts: pts))
        }
        if status != noErr {
            Log.error("VTCompressionSessionEncodeFrame: \(status)")
            onDrop()
        }
    }

    // MARK: - AVCC -> Annex-B

    private static func parameterSet(_ format: CMFormatDescription, _ codec: Codec, _ index: Int,
                                     _ ptr: UnsafeMutablePointer<UnsafePointer<UInt8>?>?, _ size: UnsafeMutablePointer<Int>?,
                                     _ count: UnsafeMutablePointer<Int>?, _ nalLength: UnsafeMutablePointer<Int32>?) -> OSStatus {
        if codec == .hevc {
            return CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
                format, parameterSetIndex: index, parameterSetPointerOut: ptr, parameterSetSizeOut: size,
                parameterSetCountOut: count, nalUnitHeaderLengthOut: nalLength)
        }
        return CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            format, parameterSetIndex: index, parameterSetPointerOut: ptr, parameterSetSizeOut: size,
            parameterSetCountOut: count, nalUnitHeaderLengthOut: nalLength)
    }

    private static let startCode = Data([0, 0, 0, 1])

    static func annexB(_ sample: CMSampleBuffer, codec: Codec) -> (data: Data, keyframe: Bool)? {
        guard let block = CMSampleBufferGetDataBuffer(sample), let format = CMSampleBufferGetFormatDescription(sample) else {
            return nil
        }
        var keyframe = true
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]],
           let first = attachments.first, let notSync = first[kCMSampleAttachmentKey_NotSync] as? Bool {
            keyframe = !notSync
        }

        var out = Data()
        var nalLengthSize: Int32 = 4
        var count = 0
        guard parameterSet(format, codec, 0, nil, nil, &count, &nalLengthSize) == noErr else { return nil }
        if keyframe {
            for i in 0..<count {
                var ptr: UnsafePointer<UInt8>?
                var size = 0
                guard parameterSet(format, codec, i, &ptr, &size, nil, nil) == noErr, let ptr else { return nil }
                out.append(startCode)
                out.append(ptr, count: size)
            }
        }

        let total = CMBlockBufferGetDataLength(block)
        var avcc = Data(count: total)
        let copied = avcc.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: total, destination: $0.baseAddress!) }
        guard copied == noErr else { return nil }
        let lenSize = Int(nalLengthSize)
        var offset = 0
        out.reserveCapacity(out.count + total + 16)
        while offset + lenSize <= total {
            var nalLength = 0
            for i in 0..<lenSize { nalLength = nalLength << 8 | Int(avcc[offset + i]) }
            offset += lenSize
            guard nalLength > 0, offset + nalLength <= total else { break }
            out.append(startCode)
            out.append(avcc.subdata(in: offset..<offset + nalLength))
            offset += nalLength
        }
        return (out, keyframe)
    }
}

/// The clock the encoder sees. The encoder saves the data it did not spend while the screen stood still and then spends
/// it all at once: after a pause, scrolling at 80 Mbit/s came out at 200 to 400, more than a tablet takes in at full
/// speed. So a pause counts as two frames at most.
struct EncoderTimeline {
    private let longestStep: CMTime
    private var last: CMTime?
    private var now = CMTime.zero

    init(fps: Int) { longestStep = CMTime(value: 2, timescale: CMTimeScale(max(fps, 1))) }

    /// `pts` must grow from call to call.
    mutating func advance(to pts: CMTime) -> CMTime {
        if let last {
            now = now + CMTimeConvertScale(min(pts - last, longestStep), timescale: pts.timescale, method: .roundTowardPositiveInfinity)
        } else {
            now = pts
        }
        last = pts
        return now
    }
}
