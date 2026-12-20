import SwiftUI
import SoundScrubCore

struct DetailView: View {
    @ObservedObject var model: Model
    @Binding var importing: Bool

    var body: some View {
        if let rec = model.selected {
            VStack(alignment: .leading, spacing: 18) {
                HeaderRow(model: model, recording: rec)
                WaveformCard(model: model, recording: rec)
                StrengthSection(model: model)
                Spacer(minLength: 0)
                ExportCard(model: model)
            }
            .padding(28)
        } else {
            EmptyDetail(model: model, importing: $importing)
        }
    }
}

struct HeaderRow: View {
    @ObservedObject var model: Model
    let recording: Recording

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(recording.name).font(.system(size: 22, weight: .bold)).lineLimit(1).truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                Text("\(formatDuration(recording.info.duration)) · \(recording.info.codec) · \(String(format: "%g", recording.info.sampleRate / 1000)) kHz")
                    .font(.system(size: 14)).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            ModeControl(model: model)
        }
    }
}

struct ModeControl: View {
    @ObservedObject var model: Model

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Mode.allCases) { m in
                Button { model.mode = m } label: {
                    Text(m.title).font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .foregroundStyle(model.mode == m ? Color.white : Theme.text)
                        .background(model.mode == m ? Theme.indigo : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(m.title) mode")
                .accessibilityHint(m.summary)
                .accessibilityAddTraits(model.mode == m ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
    }
}

struct WaveformCard: View {
    @ObservedObject var model: Model
    let recording: Recording

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ToggleButton(title: "Original", selected: !model.showCleaned, tint: Theme.indigo, enabled: true) {
                    model.showCleaned = false
                }
                ToggleButton(title: "Cleaned", selected: model.showCleaned, tint: Theme.teal,
                             enabled: recording.cleanedPeaks != nil) { model.showCleaned = true }
                Spacer()
                if recording.cleanedPeaks == nil {
                    Text("Export to see the cleaned version.").font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
                }
            }
            let showing = model.showCleaned ? recording.cleanedPeaks : nil
            WaveformView(peaks: showing ?? recording.peaks, color: showing != nil ? Theme.teal : Theme.indigo)
                .frame(height: 150)
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border, lineWidth: 1))
                .accessibilityElement()
                .accessibilityLabel(showing != nil ? "Waveform of the cleaned audio" : "Waveform of the original audio")
        }
    }
}

struct ToggleButton: View {
    let title: String
    let selected: Bool
    let tint: Color
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .foregroundStyle(selected ? Color.white : (enabled ? Theme.text : Theme.secondaryText))
                .background(selected ? tint : Color.white, in: Capsule())
                .overlay(Capsule().stroke(selected ? tint : Theme.border, lineWidth: 1))
                .opacity(enabled ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct StrengthSection: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cleanup strength").font(.system(size: 14, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(Preset.allCases) { p in
                    Button { model.preset = p } label: {
                        Text(p.rawValue).font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .foregroundStyle(model.preset == p ? Color.white : Theme.text)
                            .background(model.preset == p ? Theme.indigo : Color.white, in: Capsule())
                            .overlay(Capsule().stroke(model.preset == p ? Theme.indigo : Theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(p.rawValue) preset")
                    .accessibilityAddTraits(model.preset == p ? .isSelected : [])
                }
            }
            Text(model.preset.summary).font(.system(size: 13)).foregroundStyle(Theme.secondaryText)
        }
    }
}

struct ExportCard: View {
    @ObservedObject var model: Model

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if model.busy {
                    HStack(spacing: 10) {
                        ProgressView(value: model.progress).tint(Theme.indigo)
                        Text("\(Int((model.progress * 100).rounded())) %").monospacedDigit()
                            .font(.system(size: 13)).foregroundStyle(Theme.secondaryText).frame(width: 46, alignment: .trailing)
                        Button("Cancel") { model.cancel() }
                            .buttonStyle(.plain).foregroundStyle(Theme.indigo).font(.system(size: 13, weight: .medium))
                            .accessibilityLabel("Cancel processing")
                    }
                }
                Text(model.status).font(.system(size: 13)).foregroundStyle(Theme.secondaryText).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { model.export() } label: {
                Text("Export WAV…").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 18).padding(.vertical, 9)
                    .background(Theme.indigo, in: RoundedRectangle(cornerRadius: 10))
                    .opacity(model.busy ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .keyboardShortcut(.defaultAction)
            .accessibilityLabel("Export 16 kilohertz WAV")
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border, lineWidth: 1))
    }
}

struct EmptyDetail: View {
    @ObservedObject var model: Model
    @Binding var importing: Bool

    var body: some View {
        VStack(spacing: 10) {
            if let name = model.loadingName {
                ProgressView()
                Text("Reading \(name)…").foregroundStyle(Theme.secondaryText)
            } else {
                Text("Clean up a recording").font(.system(size: 22, weight: .bold))
                Text("Add an m4a, wav, or mp3 file. SoundScrub exports a 16 kHz mono WAV.")
                    .foregroundStyle(Theme.secondaryText)
                Button { importing = true } label: {
                    Text("Add recording").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 9)
                        .background(Theme.indigo, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add recording")
                .padding(.top, 6)
                if model.status.hasPrefix("Couldn't") {
                    Text(model.status).font(.callout).foregroundStyle(Color(hex: 0xB42318)).padding(.top, 8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
