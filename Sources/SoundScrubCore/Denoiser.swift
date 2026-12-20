import Foundation

/// Conservative spectral-subtraction style denoiser tuned for ASR, not for listening.
///
/// - STFT: 512-point sqrt-Hann, 50 % overlap (perfect reconstruction with sqrt-Hann on both sides).
/// - Noise floor: per-bin minimum statistics over ~3 s (4 rotating sub-windows), no VAD needed,
///   which suits lecture audio where the room never goes fully quiet.
/// - Gain: Wiener-like `1 - over * N/P`, clamped to a floor and smoothed over time.
///   The floor (`maxAttenuationDB`) is the main artifact control: ASR models handle residual
///   noise much better than musical-noise / over-suppression, so the default is deliberately mild.
public struct DenoiseSettings: Sendable, Equatable {
    public var maxAttenuationDB: Float = 9
    public var overSubtraction: Float = 1.2
    public var gainSmoothing: Float = 0.6   // 0 = none, closer to 1 = smoother
    public init() {}
}

public struct Denoiser {
    public static func process(_ x: [Float], settings: DenoiseSettings = .init()) -> [Float] {
        let n = 512, hop = 256, bins = n / 2 + 1
        guard x.count > n else { return x }
        let fft = FFT(size: n)
        let win: [Float] = (0..<n).map { sqrt(0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(n))) }

        let pad = n
        var padded = [Float](repeating: 0, count: pad + x.count + pad + hop)
        for i in 0..<x.count { padded[pad + i] = x[i] }
        let frames = (padded.count - n) / hop + 1

        var out = [Float](repeating: 0, count: padded.count)
        var re = [Float](repeating: 0, count: n), im = [Float](repeating: 0, count: n)

        let floorGain = pow(10, -settings.maxAttenuationDB / 20)
        let subLen = 47  // ~0.75 s per sub-window at 16 ms hop
        var smoothP = [Float](repeating: 0, count: bins)
        var curMin = [Float](repeating: .greatestFiniteMagnitude, count: bins)
        var subMins = [[Float]](repeating: [Float](repeating: .greatestFiniteMagnitude, count: bins), count: 4)
        var subIdx = 0, inSub = 0
        var prevGain = [Float](repeating: 1, count: bins)
        let minBias: Float = 1.8  // min-statistics underestimates the mean; compensate

        for f in 0..<frames {
            let s = f * hop
            for i in 0..<n { re[i] = padded[s + i] * win[i]; im[i] = 0 }
            fft.transform(&re, &im)

            var gains = [Float](repeating: 1, count: bins)
            for k in 0..<bins {
                let p = re[k] * re[k] + im[k] * im[k]
                smoothP[k] = f == 0 ? p : 0.85 * smoothP[k] + 0.15 * p
                if smoothP[k] < curMin[k] { curMin[k] = smoothP[k] }
                var noise = curMin[k]
                for m in subMins where m[k] < noise { noise = m[k] }
                noise *= minBias
                let g = p > 1e-12 ? 1 - settings.overSubtraction * noise / p : 1
                let clamped = max(floorGain, min(1, g))
                let sm = settings.gainSmoothing * prevGain[k] + (1 - settings.gainSmoothing) * clamped
                gains[k] = sm
                prevGain[k] = sm
            }
            inSub += 1
            if inSub >= subLen {
                subMins[subIdx] = curMin
                subIdx = (subIdx + 1) % subMins.count
                curMin = [Float](repeating: .greatestFiniteMagnitude, count: bins)
                inSub = 0
            }

            for k in 0..<bins { re[k] *= gains[k]; im[k] *= gains[k] }
            for k in 1..<(n / 2) { re[n - k] = re[k]; im[n - k] = -im[k] }
            im[0] = 0; im[n / 2] = 0
            fft.transform(&re, &im, inverse: true)
            for i in 0..<n { out[s + i] += re[i] * win[i] }
        }
        return Array(out[pad..<(pad + x.count)])
    }
}
