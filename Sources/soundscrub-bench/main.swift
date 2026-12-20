import Foundation
import SoundScrubCore
import WhisperKit

// soundscrub-bench <audio> [--reference ref.txt] [--model small.en] [--presets raw,hpf,level,denoise] [--out DIR]
//
// Cleans <audio> with each preset, transcribes every variant with WhisperKit, and writes report.md.
// With --reference the table shows true WER. Without it, the table shows the word-level difference
// from the raw transcript, which is NOT accuracy: it only shows where the cleanup changed the output.

func fail(_ m: String) -> Never { FileHandle.standardError.write(Data((m + "\n").utf8)); exit(1) }

var args = Array(CommandLine.arguments.dropFirst())
func opt(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...(i + 1)); return v
}
let referencePath = opt("--reference")
let model = opt("--model") ?? "small.en"
let presetNames = (opt("--presets") ?? Preset.allCases.map(\.rawValue).joined(separator: ",")).split(separator: ",").map(String.init)
let outDir = URL(fileURLWithPath: opt("--out") ?? "bench-out", isDirectory: true)
guard let inputPath = args.first else {
    fail("usage: soundscrub-bench <audio> [--reference ref.txt] [--model small.en] [--presets raw,hpf,level,denoise] [--out DIR]")
}
let presets = presetNames.map { n -> Preset in
    guard let p = Preset(rawValue: n) else { fail("unknown preset '\(n)'") }
    return p
}
let input = URL(fileURLWithPath: inputPath)
let stem = input.deletingPathExtension().lastPathComponent
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let reference = try referencePath.map { try String(contentsOfFile: $0, encoding: .utf8) }

print("Loading Whisper model '\(model)' (first run downloads it)...")
let whisper = try await WhisperKit(WhisperKitConfig(model: model))

print("Decoding \(input.lastPathComponent)...")
let samples = try AudioIO.load16kMono(url: input)
print(String(format: "  %.1f min of audio", Double(samples.count) / 16_000 / 60))

struct Row { let preset: Preset; let seconds: Double; let transcript: String }
var rows: [Row] = []
for preset in presets {
    let t0 = Date()
    let wav = outDir.appendingPathComponent("\(stem).\(preset.rawValue).wav")
    try AudioIO.writeWAV16k(Pipeline.run(samples, preset: preset), to: wav)
    let cleanTime = Date().timeIntervalSince(t0)
    print("Transcribing [\(preset.rawValue)] (cleanup \(String(format: "%.1f", cleanTime)) s)...")
    let results = try await whisper.transcribe(audioPath: wav.path)
    let text = results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    try text.write(to: outDir.appendingPathComponent("\(stem).\(preset.rawValue).txt"), atomically: true, encoding: .utf8)
    rows.append(Row(preset: preset, seconds: cleanTime, transcript: text))
}

var md = "# SoundScrub benchmark: \(input.lastPathComponent)\n\nModel: `\(model)`\n\n"
let base = rows.first(where: { $0.preset == .raw })?.transcript ?? rows[0].transcript
if let reference {
    md += "| preset | WER | sub | del | ins | ref words | cleanup s |\n|---|---|---|---|---|---|---|\n"
    var diffs = ""
    for r in rows {
        let w = WER.compute(reference: reference, hypothesis: r.transcript)
        md += String(format: "| %@ | %.2f%% | %d | %d | %d | %d | %.1f |\n", r.preset.rawValue, w.wer * 100,
                     w.substitutions, w.deletions, w.insertions, w.referenceWords, r.seconds)
        diffs += "\n## Diff vs reference: \(r.preset.rawValue)\n\n\(WER.render(w.ops))\n"
    }
    md += diffs
} else {
    md += "_No reference transcript: values below are differences from the `\(rows[0].preset.rawValue)` transcript, not accuracy._\n\n"
    md += "| preset | word diff vs baseline | words | cleanup s |\n|---|---|---|---|\n"
    var diffs = ""
    for r in rows {
        let w = WER.compute(reference: base, hypothesis: r.transcript)
        md += String(format: "| %@ | %.2f%% | %d | %.1f |\n", r.preset.rawValue, w.wer * 100, WER.normalize(r.transcript).count, r.seconds)
        diffs += "\n## Diff vs baseline: \(r.preset.rawValue)\n\n\(WER.render(w.ops))\n"
    }
    md += diffs
}
let report = outDir.appendingPathComponent("report.md")
try md.write(to: report, atomically: true, encoding: .utf8)
print("\n" + md.components(separatedBy: "\n\n##").first! + "\nFull report: \(report.path)")
