import Foundation

/// Gentle, slow leveling for far-field recordings where the speaker drifts toward/away from the phone.
/// Not a compressor: gain moves over seconds, is capped, and is frozen on near-silence so noise isn't pumped up.
public struct Leveler {
    public static func process(
        _ x: [Float], sampleRate: Float = 16_000,
        targetRMSdB: Float = -22, maxBoostDB: Float = 15, maxCutDB: Float = 6,
        silenceGateDB: Float = -55, peakCeiling: Float = 0.95,
        progress: ProgressHandler? = nil
    ) throws -> [Float] {
        let block = Int(sampleRate * 0.5)
        guard x.count >= block else { return x }
        let nBlocks = x.count / block
        var gainsDB = [Float](repeating: 0, count: nBlocks)
        var last: Float = 0
        for b in 0..<nBlocks {
            if b % 256 == 0 { try Task.checkCancellation(); progress?(0.3 * Double(b) / Double(nBlocks)) }
            var sum: Float = 0
            for i in (b * block)..<((b + 1) * block) { sum += x[i] * x[i] }
            let rmsDB = 10 * log10(max(sum / Float(block), 1e-12))
            if rmsDB < silenceGateDB {
                gainsDB[b] = last
            } else {
                let want = max(-maxCutDB, min(maxBoostDB, targetRMSdB - rmsDB))
                last = 0.8 * last + 0.2 * want   // slow attack/release
                gainsDB[b] = last
            }
        }
        var y = [Float](repeating: 0, count: x.count)
        let tick = max(1, x.count / 100)
        for i in 0..<x.count {
            if i % tick == 0 { try Task.checkCancellation(); progress?(0.3 + 0.7 * Double(i) / Double(x.count)) }
            // Linear interpolation of dB gain between block centers.
            let pos = (Float(i) - Float(block) / 2) / Float(block)
            let b0 = max(0, min(nBlocks - 1, Int(floor(pos))))
            let b1 = min(nBlocks - 1, b0 + 1)
            let t = max(0, min(1, pos - Float(b0)))
            let g = pow(10, (gainsDB[b0] * (1 - t) + gainsDB[b1] * t) / 20)
            y[i] = x[i] * g
        }
        // Soft safety: scale whole file down only if the peak would clip.
        let peak = y.reduce(0) { max($0, abs($1)) }
        if peak > peakCeiling {
            let s = peakCeiling / peak
            for i in 0..<y.count { y[i] *= s }
        }
        progress?(1)
        return y
    }
}
