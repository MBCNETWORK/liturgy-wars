import SwiftUI

@main
struct LiturgyWarsApp: App {
    @StateObject private var deckStore = DeckStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(deckStore)
                .preferredColorScheme(.dark)
        }
    }
}
