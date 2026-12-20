import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model = Model()
    @State private var importing = false

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(model: model, importing: $importing)
                .frame(width: 230)
            Divider()
            DetailView(model: model, importing: $importing)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .onOpenURL { model.add([$0]) }   // Finder: Open With, or `open -a SoundScrub file.m4a`
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .mpeg4Audio, .wav, .mp3],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { model.add(urls) }
        }
    }
}
