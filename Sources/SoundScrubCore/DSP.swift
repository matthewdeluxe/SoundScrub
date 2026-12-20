import Foundation

/// Minimal in-place radix-2 complex FFT. Pure Swift on purpose: no Accelerate API surface to get
/// wrong, and at N = 512 it is fast enough in release builds (a 1 h file is ~225k frames).
struct FFT {
    let n: Int
    private let cosT: [Float]
    private let sinT: [Float]
    private let rev: [Int]

    init(size n: Int) {
        precondition(n > 1 && (n & (n - 1)) == 0, "FFT size must be a power of two")
        self.n = n
        cosT = (0..<n / 2).map { Float(cos(2 * Double.pi * Double($0) / Double(n))) }
        sinT = (0..<n / 2).map { Float(-sin(2 * Double.pi * Double($0) / Double(n))) }
        var r = [Int](repeating: 0, count: n)
        let bits = n.trailingZeroBitCount
        for i in 0..<n {
            var x = i, y = 0
            for _ in 0..<bits { y = (y << 1) | (x & 1); x >>= 1 }
            r[i] = y
        }
        rev = r
    }

    /// Forward transform. For the inverse, pass `inverse: true` (output is scaled by 1/n).
    func transform(_ re: inout [Float], _ im: inout [Float], inverse: Bool = false) {
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                transform(re: r.baseAddress!, im: i.baseAddress!, inverse: inverse)
            }
        }
    }

    /// Pointer variant: no bounds checks, no copies. `re` and `im` must each hold `n` floats.
    func transform(re: UnsafeMutablePointer<Float>, im: UnsafeMutablePointer<Float>, inverse: Bool = false) {
        cosT.withUnsafeBufferPointer { cosT in
        sinT.withUnsafeBufferPointer { sinT in
        rev.withUnsafeBufferPointer { rev in
            for i in 0..<n {
                let j = rev[i]
                if j > i {
                    let tr = re[i]; re[i] = re[j]; re[j] = tr
                    let ti = im[i]; im[i] = im[j]; im[j] = ti
                }
            }
            let sign: Float = inverse ? -1 : 1
            var len = 2
            while len <= n {
                let half = len / 2, step = n / len
                var start = 0
                while start < n {
                    for k in 0..<half {
                        let wr = cosT[k * step]
                        let wi = sign * sinT[k * step]
                        let a = start + k, b = a + half
                        let tr = re[b] * wr - im[b] * wi
                        let ti = re[b] * wi + im[b] * wr
                        re[b] = re[a] - tr; im[b] = im[a] - ti
                        re[a] += tr; im[a] += ti
                    }
                    start += len
                }
                len <<= 1
            }
            if inverse {
                let sc = 1 / Float(n)
                for i in 0..<n { re[i] *= sc; im[i] *= sc }
            }
        }}}
    }
}

/// Second-order Butterworth high-pass (RBJ biquad), applied forward only (causal, no ringing tricks).
struct HighPass {
    static func apply(_ x: [Float], cutoffHz: Float, sampleRate: Float) -> [Float] {
        let w0 = 2 * Float.pi * cutoffHz / sampleRate
        let q: Float = 0.70710678
        let alpha = sin(w0) / (2 * q)
        let c = cos(w0)
        let b0 = (1 + c) / 2, b1 = -(1 + c), b2 = (1 + c) / 2
        let a0 = 1 + alpha, a1 = -2 * c, a2 = 1 - alpha
        let nb0 = b0 / a0, nb1 = b1 / a0, nb2 = b2 / a0, na1 = a1 / a0, na2 = a2 / a0
        var y = [Float](repeating: 0, count: x.count)
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0
        for i in 0..<x.count {
            let v = nb0 * x[i] + nb1 * x1 + nb2 * x2 - na1 * y1 - na2 * y2
            x2 = x1; x1 = x[i]; y2 = y1; y1 = v
            y[i] = v
        }
        return y
    }
}
