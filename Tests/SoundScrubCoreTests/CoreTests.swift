import XCTest
@testable import SoundScrubCore

final class CoreTests: XCTestCase {
    func testWERBasics() {
        let r = WER.compute(reference: "the quick brown fox", hypothesis: "The quick, brown dog jumps")
        XCTAssertEqual(r.substitutions, 1)
        XCTAssertEqual(r.insertions, 1)
        XCTAssertEqual(r.deletions, 0)
        XCTAssertEqual(r.wer, 0.5, accuracy: 1e-9)
    }

    func testFFTRoundTrip() {
        let fft = FFT(size: 64)
        var re = (0..<64).map { Float(sin(Double($0) * 0.3)) }
        var im = [Float](repeating: 0, count: 64)
        let orig = re
        fft.transform(&re, &im)
        fft.transform(&re, &im, inverse: true)
        for i in 0..<64 { XCTAssertEqual(re[i], orig[i], accuracy: 1e-4) }
    }

    func testDenoiserKeepsLengthAndReducesStationaryNoise() throws {
        var seed: UInt64 = 1
        func rnd() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) - 0.5 }
        let x = (0..<16_000 * 6).map { _ in 0.05 * rnd() }
        let y = try Denoiser.process(x)
        XCTAssertEqual(x.count, y.count)
        let e = { (v: [Float]) in v.suffix(32_000).reduce(0) { $0 + $1 * $1 } }
        XCTAssertLessThan(e(y), e(x) * 0.5)
    }

    func testPipelineLengthPreserved() throws {
        let x = (0..<48_000).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        for p in Preset.allCases { XCTAssertEqual(try Pipeline.run(x, preset: p).count, x.count) }
    }

    func testFastDenoiserMatchesReference() throws {
        var seed: UInt64 = 7
        func rnd() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) - 0.5 }
        // 20 s of noise with an amplitude-modulated tone, long enough to rotate the min-statistics windows.
        let x = (0..<16_000 * 20).map { i in 0.03 * rnd() + 0.2 * sin(Float(i) * 0.07) * (0.5 + 0.5 * sin(Float(i) * 0.0003)) }
        var strong = DenoiseSettings(); strong.maxAttenuationDB = 14
        for s in [DenoiseSettings(), strong] {
            let a = Denoiser.processReference(x, settings: s), b = try Denoiser.process(x, settings: s)
            XCTAssertEqual(a.count, b.count)
            var maxDiff: Float = 0
            for i in 0..<a.count { maxDiff = max(maxDiff, abs(a[i] - b[i])) }
            XCTAssertLessThan(maxDiff, 1e-5)
        }
    }

    func testListeningPresetLengthPreserved() throws {
        let x = (0..<48_000).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        XCTAssertEqual(try Pipeline.run(x, preset: .listening).count, x.count)
    }

    func testModeDefaults() {
        XCTAssertEqual(Mode.transcription.defaultPreset, .level)
        XCTAssertEqual(Mode.listening.defaultPreset, .denoise)
        XCTAssertEqual(Pipeline.defaultPreset, Pipeline.defaultMode.defaultPreset)
    }

    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock(); private var v: [Double] = []
        func add(_ p: Double) { lock.lock(); v.append(p); lock.unlock() }
        var values: [Double] { lock.lock(); defer { lock.unlock() }; return v }
    }

    func testProgressIsMonotonicAndEndsAtOne() throws {
        let x = (0..<16_000 * 30).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        for preset in [Preset.raw, .level, .denoise, .listening] {
            let r = Recorder()
            _ = try Pipeline.run(x, preset: preset, progress: { r.add($0) })
            let v = r.values
            XCTAssertFalse(v.isEmpty, "\(preset)")
            XCTAssertEqual(v.last ?? 0, 1.0, accuracy: 1e-9, "\(preset)")
            XCTAssertEqual(v, v.sorted(), "\(preset) not monotonic")
            XCTAssertTrue(v.allSatisfy { $0 >= 0 && $0 <= 1 }, "\(preset) out of range")
        }
    }

    func testCleanReportsAcrossAllStages() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        try AudioIO.writeWAV16k((0..<16_000 * 20).map { Float(sin(Double($0) * 0.05)) * 0.1 }, to: url)
        let r = Recorder()
        try Pipeline.clean(input: url, output: out, preset: .denoise, progress: { r.add($0) })
        let v = r.values
        XCTAssertEqual(v.last ?? 0, 1.0, accuracy: 1e-9)
        XCTAssertEqual(v, v.sorted())
        XCTAssertGreaterThan(v.count, 10)
    }

    func testCancellationThrows() async throws {
        let x = (0..<16_000 * 60).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        let task = Task.detached { try Pipeline.run(x, preset: .denoise) }
        task.cancel()
        do { _ = try await task.value; XCTFail("expected cancellation") }
        catch is CancellationError {}
    }

    func testWaveformPeaks() {
        let x: [Float] = (0..<1000).map { $0 < 500 ? 0.1 : 0.4 }
        let p = Waveform.peaks(x, bars: 10)
        XCTAssertEqual(p.count, 10)
        XCTAssertEqual(p.max() ?? 0, 1, accuracy: 1e-6)
        XCTAssertLessThan(p[0], p[9])
        XCTAssertEqual(Waveform.peaks([], bars: 10), [])
    }

    func testAudioInfo() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        try AudioIO.writeWAV16k([Float](repeating: 0.1, count: 32_000), to: url)
        let i = try AudioIO.info(url: url)
        XCTAssertEqual(i.duration, 2, accuracy: 0.01)
        XCTAssertEqual(i.sampleRate, 16_000)
        XCTAssertEqual(i.codec, "PCM")
    }
}
