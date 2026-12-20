import SwiftUI
import AppKit
import SoundScrubCore

struct Recording: Identifiable {
    let id = UUID()
    let url: URL
    let info: AudioInfo
    var peaks: [Float]
    var cleanedPeaks: [Float]?
    var name: String { url.lastPathComponent }
}

@MainActor
final class Model: ObservableObject {
    nonisolated static let bars = 140

    @Published var recordings: [Recording] = []
    @Published var selectedID: Recording.ID?
    @Published var loadingName: String?
    @Published var showCleaned = false
    @Published var mode: Mode = Pipeline.defaultMode {
        didSet { if mode != oldValue { preset = mode.defaultPreset } }
    }
    @Published var preset: Preset = Pipeline.defaultPreset {
        didSet { if preset != oldValue { invalidateCleaned() } }
    }
    @Published var status = "Add a recording to begin."
    @Published var busy = false
    @Published var progress: Double = 0
    private var task: Task<Void, Never>?

    var selected: Recording? { recordings.first { $0.id == selectedID } }

    func cancel() { task?.cancel() }

    // MARK: Adding recordings

    func add(_ urls: [URL]) {
        for url in urls {
            if let existing = recordings.first(where: { $0.url == url }) { selectedID = existing.id; continue }
            loadingName = url.lastPathComponent
            _ = url.startAccessingSecurityScopedResource()   // kept for the session so Export can re-read the file
            Task {
                do {
                    let (info, peaks) = try await Task.detached(priority: .userInitiated) { () -> (AudioInfo, [Float]) in
                        let info = try AudioIO.info(url: url)
                        let samples = try AudioIO.load16kMono(url: url)
                        return (info, Waveform.peaks(samples, bars: Model.bars))
                    }.value
                    let r = Recording(url: url, info: info, peaks: peaks)
                    recordings.append(r)
                    selectedID = r.id
                    showCleaned = false
                    status = "Ready."
                } catch {
                    status = "Couldn't open \(url.lastPathComponent): \(error.localizedDescription)"
                }
                loadingName = nil
            }
        }
    }

    func select(_ id: Recording.ID) {
        selectedID = id
        showCleaned = false
    }

    private func invalidateCleaned() {
        for i in recordings.indices { recordings[i].cleanedPeaks = nil }
        showCleaned = false
    }

    // MARK: Cleaning and export

    func export() {
        guard let rec = selected else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.nameFieldStringValue = rec.url.deletingPathExtension().lastPathComponent + ".16k.wav"
        guard panel.runModal() == .OK, let output = panel.url else { return }
        busy = true
        progress = 0
        status = "Processing…"
        let preset = preset, input = rec.url, id = rec.id
        let model = self
        task = Task.detached(priority: .userInitiated) {
            let started = Date()
            do {
                let peaks = try Pipeline.cleanSummarizing(input: input, output: output, preset: preset, bars: Model.bars) { p in
                    Task { @MainActor in model.progress = max(model.progress, p) }
                }
                let s = String(format: "%.1f", Date().timeIntervalSince(started))
                await MainActor.run {
                    if let i = model.recordings.firstIndex(where: { $0.id == id }) {
                        model.recordings[i].cleanedPeaks = peaks
                        if model.selectedID == id { model.showCleaned = true }
                    }
                    model.status = "Saved \(output.lastPathComponent) in \(s) s."
                    model.busy = false
                    model.progress = 1
                }
            } catch is CancellationError {
                await MainActor.run { model.status = "Cancelled."; model.busy = false }
            } catch {
                await MainActor.run { model.status = "Failed: \(error.localizedDescription)"; model.busy = false }
            }
        }
    }
}
