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
    @Published var mode: Mode = Pipeline.defaultMode {
        didSet { if mode != oldValue { preset = mode.defaultPreset } }
    }
    @Published var preset: Preset = Pipeline.defaultPreset
    @Published var status = "Choose an audio file (m4a, wav, mp3)."
    @Published var busy = false
    @Published var progress: Double = 0
    private var task: Task<Void, Never>?

    func cancel() { task?.cancel() }

    func process() {
        guard let input else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.nameFieldStringValue = input.deletingPathExtension().lastPathComponent + ".16k.wav"
        guard panel.runModal() == .OK, let output = panel.url else { return }
        busy = true
        progress = 0
        status = "Processing…"
        let preset = preset
        let model = self
        task = Task.detached(priority: .userInitiated) {
            let started = Date()
            let scoped = input.startAccessingSecurityScopedResource()
            defer { if scoped { input.stopAccessingSecurityScopedResource() } }
            do {
                try Pipeline.clean(input: input, output: output, preset: preset) { p in
                    Task { @MainActor in model.progress = max(model.progress, p) }
                }
                let s = String(format: "%.1f", Date().timeIntervalSince(started))
                await MainActor.run { model.status = "Saved \(output.lastPathComponent) in \(s) s."; model.busy = false; model.progress = 1 }
            } catch is CancellationError {
                await MainActor.run { model.status = "Cancelled."; model.busy = false }
            } catch {
                await MainActor.run { model.status = "Failed: \(error.localizedDescription)"; model.busy = false }
            }
        }
    }
}

// Small, unstyled views so the interface is easy to restyle later.

struct FilePickerRow: View {
    @ObservedObject var model: Model
    @Binding var importing: Bool
    var body: some View {
        HStack {
            Button("Choose File…") { importing = true }
            Text(model.input?.lastPathComponent ?? "No file selected").foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct ModeSelector: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Mode", selection: $model.mode) {
                ForEach(Mode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(model.mode.summary).font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct AdvancedPresets: View {
    @ObservedObject var model: Model
    var body: some View {
        DisclosureGroup("Advanced") {
            VStack(alignment: .leading, spacing: 6) {
                Picker("Preset", selection: $model.preset) {
                    ForEach(Preset.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(model.preset.summary).font(.callout).foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
    }
}

struct ProgressRow: View {
    @ObservedObject var model: Model
    var body: some View {
        HStack(spacing: 10) {
            ProgressView(value: model.progress)
            Text("\(Int((model.progress * 100).rounded())) %")
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 48, alignment: .trailing)
            Button("Cancel") { model.cancel() }
        }
    }
}

struct ExportRow: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Clean and Export 16 kHz WAV…") { model.process() }
                .disabled(model.input == nil || model.busy)
                .keyboardShortcut(.defaultAction)
            if model.busy { ProgressRow(model: model) }
            Text(model.status).font(.callout)
        }
    }
}

struct ContentView: View {
    @StateObject private var model = Model()
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FilePickerRow(model: model, importing: $importing)
            ModeSelector(model: model)
            AdvancedPresets(model: model)
            ExportRow(model: model)
            Spacer()
        }
        .padding(20)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mpeg4Audio, .wav, .mp3]) { result in
            if case .success(let url) = result { model.input = url; model.status = "Ready." }
        }
    }
}
