import Foundation

/// Named cleanup recipes. The point of the benchmark is to find out which of these actually helps ASR;
/// `raw` is always included as the baseline. Order here is increasing aggressiveness.
public enum Preset: String, CaseIterable, Identifiable, Sendable {
    case raw        // resample/downmix only
    case hpf        // + 80 Hz high-pass (rumble, handling noise, HVAC)
    case level      // + slow leveling
    case denoise    // + conservative spectral denoise, then leveling

    public var id: String { rawValue }

    public var summary: String {
        switch self {
        case .raw: return "Resample to 16 kHz mono only (baseline)"
        case .hpf: return "High-pass 80 Hz"
        case .level: return "High-pass + slow level correction"
        case .denoise: return "High-pass + mild denoise + level correction"
        }
    }
}

public enum Pipeline {
    // Chosen by ear: on a real poor-conditions recording, denoise was easiest to understand (listening test, 2026-12-20).
    public static let defaultPreset: Preset = .denoise

    /// Input must already be 16 kHz mono.
    public static func run(_ samples: [Float], preset: Preset, denoise: DenoiseSettings = .init()) -> [Float] {
        var x = samples
        if preset != .raw {
            x = HighPass.apply(x, cutoffHz: 80, sampleRate: 16_000)
        }
        if preset == .denoise {
            x = Denoiser.process(x, settings: denoise)
        }
        if preset == .level || preset == .denoise {
            x = Leveler.process(x)
        }
        return x
    }

    /// Convenience: decode, process, write 16 kHz mono 16-bit WAV.
    public static func clean(input: URL, output: URL, preset: Preset) throws {
        let x = try AudioIO.load16kMono(url: input)
        try AudioIO.writeWAV16k(run(x, preset: preset), to: output)
    }
}
