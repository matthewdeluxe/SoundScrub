import Foundation

/// Named cleanup recipes. The point of the benchmark is to find out which of these actually helps ASR;
/// `raw` is always included as the baseline. Order here is increasing aggressiveness.
public enum Preset: String, CaseIterable, Identifiable, Sendable {
    case raw        // resample/downmix only
    case hpf        // + 80 Hz high-pass (rumble, handling noise, HVAC)
    case level      // + slow leveling
    case denoise    // + conservative spectral denoise, then leveling
    case listening  // + stronger denoise, tuned for human listening rather than ASR

    public var id: String { rawValue }

    public var summary: String {
        switch self {
        case .raw: return "Resample to 16 kHz mono only (baseline)"
        case .hpf: return "High-pass 80 Hz"
        case .level: return "High-pass + slow level correction"
        case .denoise: return "High-pass + mild denoise + level correction"
        case .listening: return "High-pass + stronger denoise + level correction (for human listening)"
        }
    }
}

public enum Pipeline {
    // Chosen by ear: on a real poor-conditions recording, denoise was easiest to understand (listening test, 2026-12-20).
    public static let defaultPreset: Preset = .denoise

    /// Preset to use when the output feeds a speech recognizer. On a real 10-minute stretch scored against an
    /// independent recognizer, raw/level/hpf were within noise of each other (5.1-5.4% WER) and denoise/listening
    /// were ~2 points worse, so `level` (even loudness, no spectral processing) is the pick.
    public static let transcriptionPreset: Preset = .level

    /// Denoise strength for the listening preset: deeper attenuation than ASR-tuned `denoise` (9 dB).
    public static var listeningSettings: DenoiseSettings {
        var d = DenoiseSettings(); d.maxAttenuationDB = 14; return d
    }

    /// Input must already be 16 kHz mono.
    public static func run(_ samples: [Float], preset: Preset, denoise: DenoiseSettings = .init(), listening: DenoiseSettings = Pipeline.listeningSettings) -> [Float] {
        var x = samples
        if preset != .raw {
            x = HighPass.apply(x, cutoffHz: 80, sampleRate: 16_000)
        }
        if preset == .denoise {
            x = Denoiser.process(x, settings: denoise)
        } else if preset == .listening {
            x = Denoiser.process(x, settings: listening)
        }
        if preset != .raw && preset != .hpf {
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
