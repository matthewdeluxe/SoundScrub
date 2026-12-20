import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SoundScrubCore

@main
struct SoundScrubApp: App {
    var body: some Scene {
        WindowGroup("SoundScrub") { ContentView() }
            .defaultSize(width: 520, height: 360)
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var input: URL?
    @Published var preset: Preset = Pipeline.defaultPreset
    @Published var status = "Choose an audio file (m4a, wav, mp3)."
    @Published var busy = false

    func process() {
        guard let input else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.nameFieldStringValue = input.deletingPathExtension().lastPathComponent + ".16k.wav"
        guard panel.runModal() == .OK, let output = panel.url else { return }
        busy = true
        status = "Processing…"
        let preset = preset
        Task.detached(priority: .userInitiated) {
            let started = Date()
            do {
                let scoped = input.startAccessingSecurityScopedResource()
                defer { if scoped { input.stopAccessingSecurityScopedResource() } }
                try Pipeline.clean(input: input, output: output, preset: preset)
                let s = String(format: "%.1f", Date().timeIntervalSince(started))
                await MainActor.run { self.status = "Saved \(output.lastPathComponent) in \(s) s."; self.busy = false }
            } catch {
                await MainActor.run { self.status = "Failed: \(error.localizedDescription)"; self.busy = false }
            }
        }
    }
}

struct ContentView: View {
    @StateObject private var model = Model()
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("Choose File…") { importing = true }
                Text(model.input?.lastPathComponent ?? "No file selected").foregroundStyle(.secondary).lineLimit(1)
            }
            Picker("Cleanup", selection: $model.preset) {
                ForEach(Preset.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(model.preset.summary).font(.callout).foregroundStyle(.secondary)
            Button("Clean and Export 16 kHz WAV…") { model.process() }
                .disabled(model.input == nil || model.busy)
                .keyboardShortcut(.defaultAction)
            if model.busy { ProgressView().controlSize(.small) }
            Text(model.status).font(.callout)
            Spacer()
        }
        .padding(20)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mpeg4Audio, .wav, .mp3]) { result in
            if case .success(let url) = result { model.input = url; model.status = "Ready." }
        }
    }
}
