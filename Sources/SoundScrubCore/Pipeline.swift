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

/// What the cleaned audio is for. Each mode has its own default preset; every preset stays selectable.
public enum Mode: String, CaseIterable, Identifiable, Sendable {
    case transcription  // feeding a speech recognizer
    case listening      // a person will listen to it

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .transcription: return "Transcription"
        case .listening: return "Listening"
        }
    }

    public var summary: String {
        switch self {
        case .transcription: return "Gentle cleanup for speech recognition: rumble removed, volume evened out."
        case .listening: return "Stronger cleanup so speech is easier to understand by ear."
        }
    }

    /// Transcription: `level`, which scored as well as `raw` against an independent recognizer while evening
    /// out volume (spectral denoise scored ~2 points worse). Listening: `denoise`, judged clearest by ear.
    public var defaultPreset: Preset {
        switch self {
        case .transcription: return .level
        case .listening: return .denoise
        }
    }
}

public enum Pipeline {
    /// The app opens in listening mode: the main use is making poor recordings easier to understand.
    public static let defaultMode: Mode = .listening
    public static let defaultPreset: Preset = defaultMode.defaultPreset

    /// Denoise strength for the listening preset: deeper attenuation than ASR-tuned `denoise` (9 dB).
    public static var listeningSettings: DenoiseSettings {
        var d = DenoiseSettings(); d.maxAttenuationDB = 14; return d
    }

    /// Input must already be 16 kHz mono. Reports progress in 0...1 and honors Task cancellation.
    public static func run(
        _ samples: [Float], preset: Preset, denoise: DenoiseSettings = .init(),
        listening: DenoiseSettings = Pipeline.listeningSettings, progress: ProgressHandler? = nil
    ) throws -> [Float] {
        // Stage weights: denoise dominates the time, so give it most of the bar.
        let hasDenoise = preset == .denoise || preset == .listening
        let hasLevel = preset != .raw && preset != .hpf
        let wDenoise = hasDenoise ? 0.8 : 0, wLevel = hasLevel ? (hasDenoise ? 0.15 : 0.9) : 0
        let wHPF = 1 - wDenoise - wLevel
        var done = 0.0
        var x = samples
        try Task.checkCancellation()
        if preset != .raw {
            x = HighPass.apply(x, cutoffHz: 80, sampleRate: 16_000)
        }
        done += wHPF; progress?(done)
        if hasDenoise {
            x = try Denoiser.process(x, settings: preset == .denoise ? denoise : listening,
                                     progress: scaled(progress, done, done + wDenoise))
            done += wDenoise
        }
        if hasLevel {
            x = try Leveler.process(x, progress: scaled(progress, done, done + wLevel))
            done += wLevel
        }
        progress?(1)
        return x
    }

    /// Convenience: decode, process, write 16 kHz mono 16-bit WAV. Progress covers all three stages
    /// (decode 0-15 %, cleanup 15-92 %, write 92-100 %).
    public static func clean(input: URL, output: URL, preset: Preset, progress: ProgressHandler? = nil) throws {
        _ = try cleanSummarizing(input: input, output: output, preset: preset, bars: 0, progress: progress)
    }

    /// Same as `clean`, and returns the peak envelope (`bars` values) of the cleaned audio for display.
    public static func cleanSummarizing(
        input: URL, output: URL, preset: Preset, bars: Int, progress: ProgressHandler? = nil
    ) throws -> [Float] {
        let x = try AudioIO.load16kMono(url: input, progress: scaled(progress, 0, 0.15))
        let y = try run(x, preset: preset, progress: scaled(progress, 0.15, 0.92))
        try Task.checkCancellation()
        progress?(0.92)
        try AudioIO.writeWAV16k(y, to: output)
        progress?(1)
        return Waveform.peaks(y, bars: bars)
    }
}
