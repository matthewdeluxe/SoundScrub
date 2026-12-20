import AVFoundation
import Foundation

/// Progress callback: a fraction in 0...1, called at a coarse interval. Long-running functions also honor
/// Swift Task cancellation (they throw `CancellationError`).
public typealias ProgressHandler = @Sendable (Double) -> Void

/// Maps a child stage's 0...1 progress into the `lo...hi` slice of its parent, never reporting backwards
/// and skipping updates smaller than 0.5 %.
func scaled(_ parent: ProgressHandler?, _ lo: Double, _ hi: Double) -> ProgressHandler? {
    guard let parent else { return nil }
    let state = ProgressState()
    return { p in
        let v = lo + (hi - lo) * max(0, min(1, p))
        if state.advance(to: v) { parent(v) }
    }
}

final class ProgressState: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1.0
    func advance(to v: Double) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard v >= last, v - last >= 0.005 || v >= 1 && last < 1 else { return false }
        last = v; return true
    }
}

public enum AudioIOError: Error, LocalizedError {
    case cannotCreateConverter
    case conversionFailed(String)
    case cannotCreateBuffer

    public var errorDescription: String? {
        switch self {
        case .cannotCreateConverter: return "Could not create an audio converter for this file."
        case .conversionFailed(let m): return "Audio conversion failed: \(m)"
        case .cannotCreateBuffer: return "Could not allocate an audio buffer."
        }
    }
}

/// Basic facts about an audio file, for display.
public struct AudioInfo: Sendable, Equatable {
    public let duration: Double      // seconds
    public let sampleRate: Double    // Hz, of the file as stored
    public let channels: Int
    public let codec: String         // "AAC", "ALAC", "PCM", "MP3", or a four-character code
}

/// Peak envelope for drawing a waveform.
public enum Waveform {
    /// One value per bar: the largest absolute sample in that slice, compressed with a gentle curve so quiet
    /// speech stays visible, then scaled so the tallest bar is 1.
    public static func peaks(_ x: [Float], bars: Int) -> [Float] {
        guard bars > 0, !x.isEmpty else { return [] }
        let per = max(1, x.count / bars)
        var out = [Float](repeating: 0, count: bars)
        for b in 0..<bars {
            let lo = b * per, hi = b == bars - 1 ? x.count : min(x.count, lo + per)
            guard lo < hi else { continue }
            var m: Float = 0
            for i in lo..<hi { m = max(m, abs(x[i])) }
            out[b] = m
        }
        let top = out.max() ?? 0
        guard top > 0 else { return out }
        return out.map { pow($0 / top, 0.6) }
    }
}

public enum AudioIO {
    public static let sampleRate: Double = 16_000

    /// Decodes any file AVFoundation can read (m4a, wav, mp3, caf, ...) to mono Float32 at 16 kHz.
    /// Multichannel downmix and resampling are done by AVAudioConverter (iPhone recordings are mono anyway).
    public static func load16kMono(url: URL, progress: ProgressHandler? = nil) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let inFormat = file.processingFormat
        guard let outFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false
        ), let converter = AVAudioConverter(from: inFormat, to: outFormat) else {
            throw AudioIOError.cannotCreateConverter
        }
        let chunk: AVAudioFrameCount = 65_536
        guard let inBuf = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: chunk) else {
            throw AudioIOError.cannotCreateBuffer
        }
        let outCap = AVAudioFrameCount(Double(chunk) * sampleRate / inFormat.sampleRate) + 1024
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCap) else {
            throw AudioIOError.cannotCreateBuffer
        }

        var samples: [Float] = []
        samples.reserveCapacity(Int(Double(file.length) * sampleRate / inFormat.sampleRate) + 1024)
        var reachedEnd = false

        while true {
            try Task.checkCancellation()
            progress?(file.length > 0 ? Double(file.framePosition) / Double(file.length) : 1)
            outBuf.frameLength = 0
            var convError: NSError?
            let status = converter.convert(to: outBuf, error: &convError) { _, inputStatus in
                if reachedEnd {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                do {
                    inBuf.frameLength = 0
                    try file.read(into: inBuf, frameCount: chunk)
                } catch {
                    reachedEnd = true
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                if inBuf.frameLength == 0 {
                    reachedEnd = true
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = .haveData
                return inBuf
            }
            if status == .error {
                throw AudioIOError.conversionFailed(convError?.localizedDescription ?? "unknown")
            }
            if outBuf.frameLength > 0, let ch = outBuf.floatChannelData?[0] {
                samples.append(contentsOf: UnsafeBufferPointer(start: ch, count: Int(outBuf.frameLength)))
            }
            if status == .endOfStream || (status == .haveData && outBuf.frameLength == 0 && reachedEnd) {
                break
            }
        }
        progress?(1)
        return samples
    }

    public static func info(url: URL) throws -> AudioInfo {
        let file = try AVAudioFile(forReading: url)
        let fmt = file.fileFormat
        let id = (fmt.settings[AVFormatIDKey] as? NSNumber)?.uint32Value ?? 0
        let codec: String
        switch id {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_LD: codec = "AAC"
        case kAudioFormatAppleLossless: codec = "ALAC"
        case kAudioFormatLinearPCM: codec = "PCM"
        case kAudioFormatMPEGLayer3: codec = "MP3"
        default:
            let b = [UInt8((id >> 24) & 0xff), UInt8((id >> 16) & 0xff), UInt8((id >> 8) & 0xff), UInt8(id & 0xff)]
            codec = String(bytes: b, encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? "Audio"
        }
        return AudioInfo(duration: Double(file.length) / fmt.sampleRate, sampleRate: fmt.sampleRate,
                         channels: Int(fmt.channelCount), codec: codec)
    }

    /// Writes 16-bit PCM mono WAV at 16 kHz. Hand-rolled header so the output is exactly
    /// what Whisper-family tools expect and independent of AVAudioFile settings.
    public static func writeWAV16k(_ samples: [Float], to url: URL) throws {
        let n = samples.count
        var data = Data(capacity: 44 + n * 2)
        func put32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + n * 2))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); put32(16)
        put16(1); put16(1); put32(16_000); put32(32_000); put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(n * 2))
        for s in samples {
            let c = max(-1, min(1, s))
            put16(UInt16(bitPattern: Int16((c * 32767).rounded())))
        }
        try data.write(to: url, options: .atomic)
    }
}
