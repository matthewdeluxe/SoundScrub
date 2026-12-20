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

    func testDenoiserKeepsLengthAndReducesStationaryNoise() {
        var seed: UInt64 = 1
        func rnd() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) - 0.5 }
        let x = (0..<16_000 * 6).map { _ in 0.05 * rnd() }
        let y = Denoiser.process(x)
        XCTAssertEqual(x.count, y.count)
        let e = { (v: [Float]) in v.suffix(32_000).reduce(0) { $0 + $1 * $1 } }
        XCTAssertLessThan(e(y), e(x) * 0.5)
    }

    func testPipelineLengthPreserved() {
        let x = (0..<48_000).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        for p in Preset.allCases { XCTAssertEqual(Pipeline.run(x, preset: p).count, x.count) }
    }

    func testFastDenoiserMatchesReference() {
        var seed: UInt64 = 7
        func rnd() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) - 0.5 }
        // 20 s of noise with an amplitude-modulated tone, long enough to rotate the min-statistics windows.
        let x = (0..<16_000 * 20).map { i in 0.03 * rnd() + 0.2 * sin(Float(i) * 0.07) * (0.5 + 0.5 * sin(Float(i) * 0.0003)) }
        var strong = DenoiseSettings(); strong.maxAttenuationDB = 14
        for s in [DenoiseSettings(), strong] {
            let a = Denoiser.processReference(x, settings: s), b = Denoiser.process(x, settings: s)
            XCTAssertEqual(a.count, b.count)
            var maxDiff: Float = 0
            for i in 0..<a.count { maxDiff = max(maxDiff, abs(a[i] - b[i])) }
            XCTAssertLessThan(maxDiff, 1e-5)
        }
    }

    func testListeningPresetLengthPreserved() {
        let x = (0..<48_000).map { Float(sin(Double($0) * 0.05)) * 0.1 }
        XCTAssertEqual(Pipeline.run(x, preset: .listening).count, x.count)
    }

    func testModeDefaults() {
        XCTAssertEqual(Mode.transcription.defaultPreset, .level)
        XCTAssertEqual(Mode.listening.defaultPreset, .denoise)
        XCTAssertEqual(Pipeline.defaultPreset, Pipeline.defaultMode.defaultPreset)
    }
}
