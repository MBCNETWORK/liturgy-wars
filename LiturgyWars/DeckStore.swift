import Foundation

@MainActor
final class DeckStore: ObservableObject {
    @Published var customDeckIDs: [String] = []
    private let key = "LiturgyWars.CustomDeckIDs.v1"

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: key), saved.count == 40 {
            customDeckIDs = saved
        } else {
            customDeckIDs = CardCatalog.starterTraditionalistDeck().map(\.id)
        }
    }

    var customDeckCards: [CardDefinition] {
        customDeckIDs.compactMap { CardCatalog.card(byID: $0) }
    }

    func count(of cardID: String) -> Int {
        customDeckIDs.filter { $0 == cardID }.count
    }

    func add(_ card: CardDefinition) {
        guard customDeckIDs.count < 40 else { return }
        let maxCopies = card.kind == .sanctuary ? 14 : 3
        guard count(of: card.id) < maxCopies else { return }
        customDeckIDs.append(card.id)
        save()
    }

    func remove(_ card: CardDefinition) {
        if let idx = customDeckIDs.firstIndex(of: card.id) {
            customDeckIDs.remove(at: idx)
            save()
        }
    }

    func loadPreset(_ faction: Faction) {
        let defs = faction == .traditionalist ? CardCatalog.starterTraditionalistDeck() : CardCatalog.starterModernistDeck()
        customDeckIDs = defs.map(\.id)
        save()
    }

    private func save() {
        UserDefaults.standard.set(customDeckIDs, forKey: key)
    }
}
