import SwiftUI

@main
struct SoundScrubApp: App {
    var body: some Scene {
        WindowGroup("SoundScrub") {
            ContentView()
                .frame(minWidth: 820, minHeight: 560)
                .preferredColorScheme(.light)
        }
        .defaultSize(width: 960, height: 660)
        .handlesExternalEvents(matching: Set(arrayLiteral: "*"))
    }
}
