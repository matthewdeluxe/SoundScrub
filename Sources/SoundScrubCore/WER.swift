import Foundation

public enum WER {
    public enum Op: Equatable { case equal(String), sub(ref: String, hyp: String), del(String), ins(String) }

    public struct Result {
        public let wer: Double
        public let substitutions: Int, deletions: Int, insertions: Int, referenceWords: Int
        public let ops: [Op]
    }

    /// Lowercase, strip punctuation (keeps apostrophes inside words), expand nothing else.
    /// Whisper formatting differences (casing, commas, digits vs words) should not dominate the metric;
    /// number formatting still can, so references should use the same style as the ASR output.
    public static func normalize(_ text: String) -> [String] {
        var s = text.lowercased().replacingOccurrences(of: "’", with: "'")
        s = String(s.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "'" ? Character($0) : " " })
        return s.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) }.filter { !$0.isEmpty }
    }

    public static func compute(reference: String, hypothesis: String) -> Result {
        compute(reference: normalize(reference), hypothesis: normalize(hypothesis))
    }

    public static func compute(reference r: [String], hypothesis h: [String]) -> Result {
        let n = r.count, m = h.count
        var d = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { d[i][0] = i }
        for j in 0...m { d[0][j] = j }
        if n > 0 && m > 0 {
            for i in 1...n {
                for j in 1...m {
                    let cost = r[i - 1] == h[j - 1] ? 0 : 1
                    d[i][j] = min(d[i - 1][j - 1] + cost, d[i - 1][j] + 1, d[i][j - 1] + 1)
                }
            }
        }
        var ops: [Op] = []
        var i = n, j = m, s = 0, del = 0, ins = 0
        while i > 0 || j > 0 {
            if i > 0 && j > 0 && d[i][j] == d[i - 1][j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1) {
                if r[i - 1] == h[j - 1] { ops.append(.equal(r[i - 1])) }
                else { ops.append(.sub(ref: r[i - 1], hyp: h[j - 1])); s += 1 }
                i -= 1; j -= 1
            } else if i > 0 && d[i][j] == d[i - 1][j] + 1 {
                ops.append(.del(r[i - 1])); del += 1; i -= 1
            } else {
                ops.append(.ins(h[j - 1])); ins += 1; j -= 1
            }
        }
        ops.reverse()
        let wer = n == 0 ? (m == 0 ? 0 : 1) : Double(s + del + ins) / Double(n)
        return Result(wer: wer, substitutions: s, deletions: del, insertions: ins, referenceWords: n, ops: ops)
    }

    /// Inline diff, e.g. `the [quick -> quack] brown [-fox] [+jumps]`.
    public static func render(_ ops: [Op]) -> String {
        ops.map {
            switch $0 {
            case .equal(let w): return w
            case .sub(let r, let h): return "[\(r) -> \(h)]"
            case .del(let w): return "[-\(w)]"
            case .ins(let w): return "[+\(w)]"
            }
        }.joined(separator: " ")
    }
}
