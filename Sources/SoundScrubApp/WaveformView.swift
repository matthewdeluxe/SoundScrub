import SwiftUI

/// Draws a peak envelope as vertical rounded bars, centered on the midline.
struct WaveformView: View {
    let peaks: [Float]
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            guard !peaks.isEmpty else { return }
            let slot = size.width / CGFloat(peaks.count)
            let w = max(1.5, slot * 0.62)
            for (i, p) in peaks.enumerated() {
                let h = max(4, CGFloat(p) * size.height)
                let rect = CGRect(x: CGFloat(i) * slot + (slot - w) / 2, y: (size.height - h) / 2, width: w, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(color))
            }
        }
    }
}
