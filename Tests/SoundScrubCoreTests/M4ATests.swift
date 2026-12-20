import AVFoundation
import XCTest
@testable import SoundScrubCore

/// Just Press Record produces .m4a (AAC, sometimes ALAC), occasionally with an uppercase .M4A extension.
final class M4ATests: XCTestCase {
    private func makeM4A(name: String, format: AudioFormatID, sampleRate: Double = 44_100, seconds: Double = 2) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
        var settings: [String: Any] = [
            AVFormatIDKey: format, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
        ]
        if format == kAudioFormatMPEG4AAC { settings[AVEncoderBitRateKey] = 64_000 }
        let file = try AVAudioFile(forWriting: url, settings: settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        let n = AVAudioFrameCount(sampleRate * seconds)
        let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: n)!
        buf.frameLength = n
        for i in 0..<Int(n) { buf.floatChannelData![0][i] = 0.3 * Float(sin(2 * .pi * 440 * Double(i) / sampleRate)) }
        try file.write(from: buf)
        return url
    }

    private func check(_ url: URL) throws {
        let s = try AudioIO.load16kMono(url: url)
        XCTAssertEqual(Double(s.count) / 16_000, 2.0, accuracy: 0.15, url.lastPathComponent)
        XCTAssertGreaterThan(s.map { abs($0) }.max() ?? 0, 0.1)
    }

    func testAAC() throws { try check(makeM4A(name: "a.m4a", format: kAudioFormatMPEG4AAC)) }
    func testALAC() throws { try check(makeM4A(name: "a.m4a", format: kAudioFormatAppleLossless)) }
    func testAAC48k() throws { try check(makeM4A(name: "a.m4a", format: kAudioFormatMPEG4AAC, sampleRate: 48_000)) }
    func testUppercaseExtension() throws {
        for fmt in [kAudioFormatMPEG4AAC, kAudioFormatAppleLossless] {
            let src = try makeM4A(name: "a.m4a", format: fmt)
            let dst = src.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + "-REC.M4A")
            try FileManager.default.copyItem(at: src, to: dst)
            XCTAssertEqual(dst.pathExtension, "M4A")
            try check(dst)
        }
    }
}

/// Optional: set SOUNDSCRUB_SAMPLE=/path/to/real.m4a to decode and clean a real recording.
final class RealSampleTests: XCTestCase {
    func testRealRecording() throws {
        guard let p = ProcessInfo.processInfo.environment["SOUNDSCRUB_SAMPLE"] else { throw XCTSkip("SOUNDSCRUB_SAMPLE not set") }
        let url = URL(fileURLWithPath: p)
        let t0 = Date()
        let s = try AudioIO.load16kMono(url: url)
        XCTAssertGreaterThan(s.count, 16_000)
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("real.16k.wav")
        try Pipeline.clean(input: url, output: out, preset: Pipeline.defaultPreset)
        let size = (try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0
        print("REAL: \(Double(s.count) / 16_000 / 60) min, wav \(size) bytes, \(Date().timeIntervalSince(t0)) s")
        XCTAssertEqual(size, 44 + s.count * 2)
    }

    /// Also set SOUNDSCRUB_OUT=dir to write one WAV per preset for listening comparisons.
    func testWritePresetsForListening() throws {
        let env = ProcessInfo.processInfo.environment
        guard let p = env["SOUNDSCRUB_SAMPLE"], let o = env["SOUNDSCRUB_OUT"] else { throw XCTSkip("SOUNDSCRUB_SAMPLE/SOUNDSCRUB_OUT not set") }
        let dir = URL(fileURLWithPath: o, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = URL(fileURLWithPath: p)
        let stem = url.deletingPathExtension().lastPathComponent
        let samples = try AudioIO.load16kMono(url: url)
        for preset in Preset.allCases {
            let t0 = Date()
            try AudioIO.writeWAV16k(try Pipeline.run(samples, preset: preset), to: dir.appendingPathComponent("\(stem).\(preset.rawValue).wav"))
            print("PRESET \(preset.rawValue): \(Date().timeIntervalSince(t0)) s")
        }
    }
}
