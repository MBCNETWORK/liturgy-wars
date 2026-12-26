import Foundation
import SwiftUI

enum Faction: String, CaseIterable, Codable, Identifiable {
    case traditionalist = "Traditionalist"
    case modernist = "Modernist"
    case neutral = "Neutral"

    var id: String { rawValue }

    var shortName: String {
        switch self {
        case .traditionalist: return "RadTrad"
        case .modernist: return "Modernist"
        case .neutral: return "Neutral"
        }
    }

    var primaryColor: Color {
        switch self {
        case .traditionalist: return Color(red: 0.56, green: 0.09, blue: 0.12) // Deep liturgical crimson
        case .modernist: return Color(red: 0.11, green: 0.27, blue: 0.48)      // Deep sapphire / parish blue
        case .neutral: return Color(red: 0.30, green: 0.24, blue: 0.17)        // Antique bronze-umber
        }
    }

    var secondaryColor: Color {
        switch self {
        case .traditionalist: return Color(red: 0.34, green: 0.04, blue: 0.06)
        case .modernist: return Color(red: 0.06, green: 0.15, blue: 0.30)
        case .neutral: return Color(red: 0.18, green: 0.14, blue: 0.10)
        }
    }

    var emblem: String {
        switch self {
        case .traditionalist: return "cross.fill"
        case .modernist: return "music.note"
        case .neutral: return "book.closed.fill"
        }
    }
}

enum CardKind: String, CaseIterable, Codable, Identifiable {
    case sanctuary = "Sanctuary"
    case catholic = "Catholic"
    case devotion = "Devotion"
    case argument = "Argument"
    case decree = "Decree"
    case scandal = "Scandal"

    var id: String { rawValue }

    var isSpell: Bool {
        self == .argument || self == .decree || self == .scandal
    }
}

enum Keyword: String, CaseIterable, Codable, Hashable {
    case zeal = "Zeal"               // Attacks immediately (no summoning sickness)
    case steadfast = "Steadfast"     // Does not tap when attacking
    case scrupulous = "Scrupulous"   // Strikes first in combat
    case charismatic = "Charismatic" // Heals Parish Morale equal to damage dealt
    case defender = "Defender"       // Cannot attack; blocks only

    var summary: String {
        switch self {
        case .zeal: return "Can attack the turn it enters play."
        case .steadfast: return "Does not tap when declaring an attack."
        case .scrupulous: return "Deals combat damage before non-Scrupulous Catholics."
        case .charismatic: return "Damage dealt heals your Parish Morale."
        case .defender: return "Cannot attack, but excels at blocking."
        }
    }
}

enum TargetRequirement: Equatable, Codable, Hashable {
    case none
    case ownCatholic
    case enemyCatholic
    case anyCatholic
}

enum CardEffect: Equatable, Codable, Hashable {
    case none
    case draw(Int)
    case healMorale(Int)
    case damageOpponent(Int)
    case damageEnemyCatholic(Int)
    case destroyEnemyCatholic(maxDef: Int?)
    case destroyHighAtkEnemy(minAtk: Int)
    case buffOwnBoard(atk: Int, def: Int, draw: Int)
    case debuffEnemyBoard(atk: Int)
    case debuffTargetEnemy(atk: Int)
    case buffTargetOwn(atk: Int, def: Int, zeal: Bool)
    case summonTokens(count: Int, name: String, atk: Int, def: Int, faction: Faction, art: String)
    case adjustPride(Int)
    case giveOpponentPride(pride: Int, draw: Int)
    case opponentDiscard(Int)
    case boardWipeEnemy(damage: Int, heal: Int)
    case tapAndDamageEnemy(Int)
    case tapAllAndDamageEnemy(Int)
    case untapOwnAndReducePride(pride: Int, draw: Int)
    case modalApparition
    case modalSynod
    case healAndDraw(morale: Int, draw: Int)
    case damageAndHeal(damage: Int, heal: Int)
    case reducePrideAndHeal(pride: Int, heal: Int)
    case reducePrideAndDraw(pride: Int, draw: Int)
    case bothDrawAndHeal(heal: Int)
    case drainAndDraw(damage: Int, draw: Int)
}

struct CardDefinition: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let faction: Faction
    let kind: CardKind
    let subtype: String
    let cost: Int
    let attack: Int
    let defense: Int
    let artName: String
    let keywords: [Keyword]
    let abilityTitle: String
    let rulesText: String
    let flavorText: String
    let effect: CardEffect
    let prideDelta: Int
    let devotionAtk: Int
    let devotionDef: Int
    let devotionKeyword: Keyword?
    let targetRequirement: TargetRequirement

    var typeLine: String {
        subtype.isEmpty ? kind.rawValue : "\(kind.rawValue) — \(subtype)"
    }

    init(
        id: String,
        name: String,
        faction: Faction,
        kind: CardKind,
        subtype: String = "",
        cost: Int,
        attack: Int = 0,
        defense: Int = 0,
        artName: String,
        keywords: [Keyword] = [],
        abilityTitle: String = "",
        rulesText: String,
        flavorText: String,
        effect: CardEffect = .none,
        prideDelta: Int = 0,
        devotionAtk: Int = 0,
        devotionDef: Int = 0,
        devotionKeyword: Keyword? = nil,
        targetRequirement: TargetRequirement = .none
    ) {
        self.id = id
        self.name = name
        self.faction = faction
        self.kind = kind
        self.subtype = subtype
        self.cost = cost
        self.attack = attack
        self.defense = defense
        self.artName = artName
        self.keywords = keywords
        self.abilityTitle = abilityTitle
        self.rulesText = rulesText
        self.flavorText = flavorText
        self.effect = effect
        self.prideDelta = prideDelta
        self.devotionAtk = devotionAtk
        self.devotionDef = devotionDef
        self.devotionKeyword = devotionKeyword
        self.targetRequirement = targetRequirement
    }
}

struct CardInstance: Identifiable, Equatable {
    let id: UUID
    let definition: CardDefinition

    init(definition: CardDefinition) {
        self.id = UUID()
        self.definition = definition
    }
}

struct Permanent: Identifiable, Equatable {
    let id: UUID
    let card: CardDefinition
    var isTapped: Bool = false
    var summoningSick: Bool = true
    var damageTaken: Int = 0
    var bonusAtk: Int = 0
    var bonusDef: Int = 0
    var tempAtk: Int = 0
    var tempDef: Int = 0
    var attachedDevotions: [CardDefinition] = []
    var extraKeywords: [Keyword] = []
    var tempKeywords: Set<Keyword> = []

    init(card: CardDefinition) {
        self.id = UUID()
        self.card = card
        self.summoningSick = !card.keywords.contains(.zeal)
    }

    var allKeywords: Set<Keyword> {
        var set = Set(card.keywords)
        for k in extraKeywords { set.insert(k) }
        for k in tempKeywords { set.insert(k) }
        for dev in attachedDevotions {
            if let dk = dev.devotionKeyword { set.insert(dk) }
        }
        return set
    }

    var effectiveAtk: Int {
        max(0, card.attack + bonusAtk + tempAtk + attachedDevotions.reduce(0) { $0 + $1.devotionAtk })
    }

    var effectiveDef: Int {
        max(1, card.defense + bonusDef + tempDef + attachedDevotions.reduce(0) { $0 + $1.devotionDef })
    }

    var remainingDef: Int {
        effectiveDef - damageTaken
    }

    var canAttack: Bool {
        card.kind == .catholic && !isTapped && (!summoningSick || allKeywords.contains(.zeal)) && !allKeywords.contains(.defender) && effectiveAtk > 0
    }

    var canBlock: Bool {
        card.kind == .catholic && !isTapped
    }
}

enum TurnPhase: String, Equatable {
    case main1 = "Main Phase"
    case declareAttackers = "Declare Attackers"
    case declareBlockers = "Declare Blockers"
    case main2 = "Second Main"
}

enum GameMode: String, Equatable {
    case vsAI = "Solo vs AI"
    case passAndPlay = "2-Player Pass & Play"
}

struct PlayerState: Equatable {
    var name: String
    var faction: Faction
    var morale: Int = 20
    var pride: Int = 0
    var library: [CardInstance] = []
    var hand: [CardInstance] = []
    var sanctuaries: [Permanent] = []
    var battlefield: [Permanent] = []
    var graveyard: [CardDefinition] = []
    var playedSanctuaryThisTurn: Bool = false

    var availableGrace: Int {
        sanctuaries.filter { !$0.isTapped }.count
    }

    var totalGrace: Int {
        sanctuaries.count
    }

    var totalDevotionsControlled: Int {
        battlefield.reduce(0) { $0 + $1.attachedDevotions.count }
    }
}

struct SavedDeck: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var faction: Faction
    var cardIDs: [String]
}
