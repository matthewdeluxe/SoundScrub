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
    /// Original straightforward implementation, kept as the numerical reference for tests.
    static func processReference(_ x: [Float], settings: DenoiseSettings = .init()) -> [Float] {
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

    public static func process(_ x: [Float], settings: DenoiseSettings = .init(), progress: ProgressHandler? = nil) throws -> [Float] {
        let n = 512, hop = 256, bins = n / 2 + 1
        guard x.count > n else { return x }
        let fft = FFT(size: n)
        let win: [Float] = (0..<n).map { sqrt(0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(n))) }

        let pad = n
        var padded = [Float](repeating: 0, count: pad + x.count + pad + hop)
        for i in 0..<x.count { padded[pad + i] = x[i] }
        let frames = (padded.count - n) / hop + 1
        var out = [Float](repeating: 0, count: padded.count)

        let floorGain = pow(10, -settings.maxAttenuationDB / 20)
        let over = settings.overSubtraction, smoothing = settings.gainSmoothing
        let subLen = 47, subCount = 4
        let minBias: Float = 1.8
        let big = Float.greatestFiniteMagnitude

        // All per-frame state lives in flat buffers allocated once.
        var re = [Float](repeating: 0, count: n), im = [Float](repeating: 0, count: n)
        var smoothP = [Float](repeating: 0, count: bins)
        var curMin = [Float](repeating: big, count: bins)
        var subMins = [Float](repeating: big, count: subCount * bins)   // subCount rows of `bins`
        var subMinAll = [Float](repeating: big, count: bins)            // min over rows, refreshed only on rotation
        var prevGain = [Float](repeating: 1, count: bins)
        var subIdx = 0, inSub = 0

        var cancelled = false
        let tick = max(1, frames / 200)
        padded.withUnsafeBufferPointer { padded in
        out.withUnsafeMutableBufferPointer { out in
        win.withUnsafeBufferPointer { win in
        re.withUnsafeMutableBufferPointer { re in
        im.withUnsafeMutableBufferPointer { im in
        smoothP.withUnsafeMutableBufferPointer { smoothP in
        curMin.withUnsafeMutableBufferPointer { curMin in
        subMins.withUnsafeMutableBufferPointer { subMins in
        subMinAll.withUnsafeMutableBufferPointer { subMinAll in
        prevGain.withUnsafeMutableBufferPointer { prevGain in
            let reP = re.baseAddress!, imP = im.baseAddress!
            for f in 0..<frames {
                if f % tick == 0 {
                    if Task.isCancelled { cancelled = true; return }
                    progress?(Double(f) / Double(frames))
                }
                let s = f * hop
                for i in 0..<n { reP[i] = padded[s + i] * win[i]; imP[i] = 0 }
                fft.transform(re: reP, im: imP)

                for k in 0..<bins {
                    let p = reP[k] * reP[k] + imP[k] * imP[k]
                    let sp = f == 0 ? p : 0.85 * smoothP[k] + 0.15 * p
                    smoothP[k] = sp
                    if sp < curMin[k] { curMin[k] = sp }
                    var noise = curMin[k]
                    if subMinAll[k] < noise { noise = subMinAll[k] }
                    noise *= minBias
                    let g = p > 1e-12 ? 1 - over * noise / p : 1
                    let clamped = max(floorGain, min(1, g))
                    let sm = smoothing * prevGain[k] + (1 - smoothing) * clamped
                    prevGain[k] = sm
                    reP[k] *= sm; imP[k] *= sm
                }
                inSub += 1
                if inSub >= subLen {
                    let row = subIdx * bins
                    for k in 0..<bins { subMins[row + k] = curMin[k]; curMin[k] = big }
                    for k in 0..<bins {
                        var m = subMins[k]
                        for r in 1..<subCount { let v = subMins[r * bins + k]; if v < m { m = v } }
                        subMinAll[k] = m
                    }
                    subIdx = (subIdx + 1) % subCount
                    inSub = 0
                }

                for k in 1..<(n / 2) { reP[n - k] = reP[k]; imP[n - k] = -imP[k] }
                imP[0] = 0; imP[n / 2] = 0
                fft.transform(re: reP, im: imP, inverse: true)
                for i in 0..<n { out[s + i] += reP[i] * win[i] }
            }
        }}}}}}}}}}
        if cancelled { throw CancellationError() }
        progress?(1)
        return Array(out[pad..<(pad + x.count)])
    }
}
