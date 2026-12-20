import SwiftUI

struct SidebarView: View {
    @ObservedObject var model: Model
    @Binding var importing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("RECORDINGS")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 10)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(model.recordings) { rec in
                        RecordingRow(recording: rec, selected: rec.id == model.selectedID) { model.select(rec.id) }
                    }
                    if let name = model.loadingName {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Reading \(name)").font(.callout).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 8)
            }
            Spacer(minLength: 0)
            Button { importing = true } label: {
                Label("Add recording", systemImage: "plus")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.indigo)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add recording")
            .padding(18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.sidebar)
    }
}

struct RecordingRow: View {
    let recording: Recording
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(recording.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(formatDuration(recording.info.duration)).font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(selected ? Theme.selectedRow : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(recording.name), \(formatDuration(recording.info.duration))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
