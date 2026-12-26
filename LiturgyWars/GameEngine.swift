import Foundation
import SwiftUI

enum PendingAction: Equatable {
    case none
    case selectTarget(cardInstanceID: UUID, card: CardDefinition)
    case modalApparition(cardInstanceID: UUID, card: CardDefinition)
    case modalSynod(cardInstanceID: UUID, card: CardDefinition)
}

@MainActor
final class GameEngine: ObservableObject {
    @Published var players: [PlayerState] = []
    @Published var activePlayerIndex: Int = 0
    @Published var turnNumber: Int = 1
    @Published var phase: TurnPhase = .main1
    @Published var mode: GameMode = .vsAI

    @Published var selectedAttackers: Set<UUID> = []
    /// Maps attacker Permanent.id -> blocker Permanent.id
    @Published var blockerAssignments: [UUID: UUID] = [:]
    @Published var selectedBlockerID: UUID? = nil

    @Published var pendingAction: PendingAction = .none
    @Published var battleLog: [String] = []
    @Published var statusBanner: String? = nil
    @Published var winnerIndex: Int? = nil
    @Published var showPassCurtain: Bool = false
    @Published var isAIThinking: Bool = false

    private var lastCustomDeck: [CardDefinition]? = nil

    var activePlayer: PlayerState {
        players[activePlayerIndex]
    }

    var defendingPlayerIndex: Int {
        activePlayerIndex == 0 ? 1 : 0
    }

    var defendingPlayer: PlayerState {
        players[defendingPlayerIndex]
    }

    var viewingPlayerIndex: Int {
        if mode == .vsAI { return 0 }
        if phase == .declareBlockers { return defendingPlayerIndex }
        return activePlayerIndex
    }

    var opponentIndexForView: Int {
        viewingPlayerIndex == 0 ? 1 : 0
    }

    func startNewGame(
        player1Faction: Faction,
        player2Faction: Faction,
        mode: GameMode,
        customDeck: [CardDefinition]? = nil
    ) {
        self.mode = mode
        self.lastCustomDeck = customDeck
        let deck1Defs = customDeck ?? (player1Faction == .traditionalist ? CardCatalog.starterTraditionalistDeck() : CardCatalog.starterModernistDeck())
        let deck2Defs = player2Faction == .traditionalist ? CardCatalog.starterTraditionalistDeck() : CardCatalog.starterModernistDeck()

        var p1 = PlayerState(
            name: mode == .vsAI ? "You (\(player1Faction.shortName))" : "Player 1 (\(player1Faction.shortName))",
            faction: player1Faction
        )
        var p2 = PlayerState(
            name: mode == .vsAI ? "AI (\(player2Faction.shortName))" : "Player 2 (\(player2Faction.shortName))",
            faction: player2Faction
        )

        p1.library = deck1Defs.shuffled().map { CardInstance(definition: $0) }
        p2.library = deck2Defs.shuffled().map { CardInstance(definition: $0) }

        players = [p1, p2]
        activePlayerIndex = 0
        turnNumber = 1
        phase = .main1
        selectedAttackers = []
        blockerAssignments = [:]
        selectedBlockerID = nil
        pendingAction = .none
        winnerIndex = nil
        isAIThinking = false
        showPassCurtain = false
        battleLog = [openingQuip(p1Faction: player1Faction, p2Faction: player2Faction)]

        for _ in 0..<7 {
            drawCard(for: 0, silent: true)
            drawCard(for: 1, silent: true)
        }
        // Guarantee at least 2 sanctuaries in opening hand so no player gets mana-screwed Turn 1
        ensureOpeningSanctuaries(for: 0)
        ensureOpeningSanctuaries(for: 1)

        announce("Turn 1 — \(players[0].name)’s Main Phase. Play a Sanctuary to start!")
    }

    func rematch() {
        guard players.count == 2 else { return }
        startNewGame(
            player1Faction: players[0].faction,
            player2Faction: players[1].faction,
            mode: mode,
            customDeck: lastCustomDeck
        )
    }

    private func ensureOpeningSanctuaries(for idx: Int) {
        let count = players[idx].hand.filter { $0.definition.kind == .sanctuary }.count
        if count >= 2 { return }
        let needed = 2 - count
        for _ in 0..<needed {
            if let libIdx = players[idx].library.firstIndex(where: { $0.definition.kind == .sanctuary }),
               let nonSanctIdx = players[idx].hand.firstIndex(where: { $0.definition.kind != .sanctuary }) {
                let sanct = players[idx].library.remove(at: libIdx)
                let swapped = players[idx].hand.remove(at: nonSanctIdx)
                players[idx].hand.append(sanct)
                players[idx].library.append(swapped)
                players[idx].library.shuffle()
            }
        }
    }

    func log(_ message: String) {
        battleLog.insert(message, at: 0)
        if battleLog.count > 70 { battleLog.removeLast() }
    }

    func announce(_ message: String) {
        statusBanner = message
        log(message)
    }

    func drawCard(for playerIndex: Int, silent: Bool = false) {
        guard players.indices.contains(playerIndex), winnerIndex == nil else { return }
        if players[playerIndex].library.isEmpty {
            winnerIndex = playerIndex == 0 ? 1 : 0
            announce("\(players[playerIndex].name) ran out of footnotes! \(players[winnerIndex!].name) wins!")
            return
        }
        let card = players[playerIndex].library.removeFirst()
        if players[playerIndex].hand.count < 10 {
            players[playerIndex].hand.append(card)
            if !silent { log("\(players[playerIndex].name) drew a card.") }
        } else {
            players[playerIndex].graveyard.append(card.definition)
            if !silent { log("\(players[playerIndex].name)’s hand is full; \(card.definition.name) was tabled to the archive.") }
        }
    }

    func canPlay(_ instance: CardInstance, for playerIndex: Int) -> Bool {
        guard winnerIndex == nil else { return false }
        guard playerIndex == activePlayerIndex else { return false }
        guard phase == .main1 || phase == .main2 else { return false }
        let def = instance.definition
        if def.kind == .sanctuary {
            return !players[playerIndex].playedSanctuaryThisTurn
        }
        guard players[playerIndex].availableGrace >= def.cost else { return false }
        // Catholics with ETB targeting (e.g. r/Catholicism Moderator, Inclusive-Language Editor)
        // can always be summoned even if no valid ETB target is on the board.
        if def.kind == .catholic {
            return true
        }
        switch def.targetRequirement {
        case .none:
            return true
        case .ownCatholic:
            return !players[playerIndex].battlefield.isEmpty
        case .enemyCatholic:
            return !validTargetIDs(for: def, caster: playerIndex).isEmpty
        case .anyCatholic:
            return !players[0].battlefield.isEmpty || !players[1].battlefield.isEmpty
        }
    }

    func tapCardInHand(_ instance: CardInstance, by playerIndex: Int) {
        guard canPlay(instance, for: playerIndex) else { return }
        let def = instance.definition

        if def.effect == .modalApparition {
            pendingAction = .modalApparition(cardInstanceID: instance.id, card: def)
            return
        }

        if def.effect == .modalSynod {
            pendingAction = .modalSynod(cardInstanceID: instance.id, card: def)
            return
        }

        if def.targetRequirement != .none {
            let validTargets = validTargetIDs(for: def, caster: playerIndex)
            if validTargets.isEmpty {
                // Optional ETB on a Catholic creature: summon without target
                playCard(instanceID: instance.id, by: playerIndex, targetID: nil)
            } else if validTargets.count == 1, let onlyID = validTargets.first {
                playCard(instanceID: instance.id, by: playerIndex, targetID: onlyID)
            } else {
                pendingAction = .selectTarget(cardInstanceID: instance.id, card: def)
                statusBanner = "Tap a highlighted Catholic to target with \(def.name)"
            }
            return
        }

        playCard(instanceID: instance.id, by: playerIndex, targetID: nil)
    }

    func validTargetIDs(for def: CardDefinition, caster: Int) -> [UUID] {
        let enemy = caster == 0 ? 1 : 0
        switch def.targetRequirement {
        case .none: return []
        case .ownCatholic:
            return players[caster].battlefield.map(\.id)
        case .enemyCatholic:
            if case .destroyEnemyCatholic(let maxDef) = def.effect, let maxDef {
                return players[enemy].battlefield.filter { $0.effectiveDef <= maxDef }.map(\.id)
            }
            if case .destroyHighAtkEnemy(let minAtk) = def.effect {
                return players[enemy].battlefield.filter { $0.effectiveAtk >= minAtk }.map(\.id)
            }
            return players[enemy].battlefield.map(\.id)
        case .anyCatholic:
            return players[caster].battlefield.map(\.id) + players[enemy].battlefield.map(\.id)
        }
    }

    func resolveApparitionChoice(option: Int) {
        guard case .modalApparition(let instanceID, let def) = pendingAction else { return }
        pendingAction = .none
        let caster = activePlayerIndex
        let enemy = defendingPlayerIndex
        guard spendGrace(def.cost, for: caster), removeCardFromHand(instanceID, for: caster) else { return }
        players[caster].graveyard.append(def)
        if option == 0 {
            dealMoraleDamage(3, to: enemy, source: def.name)
            addPride(3, to: caster)
            announce("\(players[caster].name) livestreamed \(def.name): 3 damage & +3 Pride!")
        } else {
            discardRandom(2, from: enemy)
            announce("\(players[caster].name) sparked an investigation: \(players[enemy].name) discards 2!")
        }
        checkWin()
    }

    func resolveSynodChoice(option: Int) {
        guard case .modalSynod(let instanceID, let def) = pendingAction else { return }
        pendingAction = .none
        let caster = activePlayerIndex
        let enemy = defendingPlayerIndex
        guard spendGrace(def.cost, for: caster), removeCardFromHand(instanceID, for: caster) else { return }
        players[caster].graveyard.append(def)
        if option == 0 {
            players[caster].morale += 3
            drawCard(for: caster)
            drawCard(for: caster)
            announce("\(players[caster].name) ratified \(def.name): +3 Morale & drew 2!")
        } else {
            addPride(3, to: enemy)
            discardRandom(1, from: enemy)
            announce("\(players[caster].name) circulated \(def.name): \(players[enemy].name) +3 Pride & discards 1!")
        }
        checkWin()
    }

    func selectTargetPermanent(_ permanentID: UUID) {
        guard case .selectTarget(let instanceID, let def) = pendingAction else { return }
        let valid = validTargetIDs(for: def, caster: activePlayerIndex)
        guard valid.contains(permanentID) else { return }
        pendingAction = .none
        playCard(instanceID: instanceID, by: activePlayerIndex, targetID: permanentID)
    }

    func cancelPendingAction() {
        pendingAction = .none
        statusBanner = nil
    }

    @discardableResult
    func playCard(instanceID: UUID, by caster: Int, targetID: UUID?) -> Bool {
        guard let handIdx = players[caster].hand.firstIndex(where: { $0.id == instanceID }) else { return false }
        let def = players[caster].hand[handIdx].definition

        if def.kind == .sanctuary {
            guard !players[caster].playedSanctuaryThisTurn else { return false }
            players[caster].hand.remove(at: handIdx)
            players[caster].playedSanctuaryThisTurn = true
            var perm = Permanent(card: def)
            perm.summoningSick = false
            players[caster].sanctuaries.append(perm)
            announce(sanctuaryBanter(def, playerName: players[caster].name, totalGrace: players[caster].totalGrace))
            applyEffect(def.effect, caster: caster, targetID: nil, sourceName: def.name)
            return true
        }

        guard spendGrace(def.cost, for: caster) else { return false }
        players[caster].hand.remove(at: handIdx)

        switch def.kind {
        case .catholic:
            var perm = Permanent(card: def)
            if def.id == "trad_sspx_dad" && players[caster].sanctuaries.contains(where: { $0.card.subtype == "Latin Sanctuary" }) {
                perm.bonusAtk += 1
                perm.bonusDef += 1
            }
            players[caster].battlefield.append(perm)
            let quip = cardBanter(def, casterName: players[caster].name, stats: "\(perm.effectiveAtk)/\(perm.effectiveDef)")
            announce(quip)
            applyEffect(def.effect, caster: caster, targetID: targetID, sourceName: def.name)
            if def.prideDelta != 0 { addPride(def.prideDelta, to: caster) }

        case .devotion:
            if let tid = targetID, let idx = players[caster].battlefield.firstIndex(where: { $0.id == tid }) {
                players[caster].battlefield[idx].attachedDevotions.append(def)
                let targetName = players[caster].battlefield[idx].card.name
                announce("\(players[caster].name) equipped \(def.name) onto \(targetName)!")
                if def.id == "trad_fifteen_scapulars" {
                    if players[caster].totalDevotionsControlled >= 2 {
                        drawCard(for: caster)
                        addPride(2, to: caster)
                        log("Expansion Pack triggered (2+ Devotions): Drew 1 card & +2 Pride!")
                    }
                } else if def.prideDelta != 0 {
                    addPride(def.prideDelta, to: caster)
                }
            } else {
                players[caster].graveyard.append(def)
            }

        case .argument, .decree, .scandal:
            players[caster].graveyard.append(def)
            let quip = cardBanter(def, casterName: players[caster].name, stats: nil)
            announce(quip)
            applyEffect(def.effect, caster: caster, targetID: targetID, sourceName: def.name)
            if def.prideDelta != 0 { addPride(def.prideDelta, to: caster) }

        case .sanctuary:
            break
        }

        cleanupDeadCatholics()
        checkWin()
        return true
    }

    private func removeCardFromHand(_ id: UUID, for caster: Int) -> Bool {
        guard let idx = players[caster].hand.firstIndex(where: { $0.id == id }) else { return false }
        players[caster].hand.remove(at: idx)
        return true
    }

    private func spendGrace(_ cost: Int, for caster: Int) -> Bool {
        guard players[caster].availableGrace >= cost else { return false }
        var remaining = cost
        for i in players[caster].sanctuaries.indices where remaining > 0 {
            if !players[caster].sanctuaries[i].isTapped {
                players[caster].sanctuaries[i].isTapped = true
                remaining -= 1
            }
        }
        return true
    }

    private func applyEffect(_ effect: CardEffect, caster: Int, targetID: UUID?, sourceName: String) {
        let enemy = caster == 0 ? 1 : 0
        switch effect {
        case .none:
            break
        case .draw(let n):
            for _ in 0..<n { drawCard(for: caster) }
        case .healMorale(let n):
            players[caster].morale += n
            log("\(players[caster].name) gained +\(n) Morale.")
        case .damageOpponent(let n):
            dealMoraleDamage(n, to: enemy, source: sourceName)
        case .damageEnemyCatholic(let dmg):
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                players[enemy].battlefield[idx].damageTaken += dmg
                log("\(sourceName) dealt \(dmg) damage to \(players[enemy].battlefield[idx].card.name).")
            }
        case .destroyEnemyCatholic:
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                let removed = players[enemy].battlefield.remove(at: idx)
                players[enemy].graveyard.append(removed.card)
                for dev in removed.attachedDevotions { players[enemy].graveyard.append(dev) }
                log("\(removed.card.name) was sent straight to the parish parking lot!")
            }
        case .destroyHighAtkEnemy:
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                let removed = players[enemy].battlefield.remove(at: idx)
                players[enemy].graveyard.append(removed.card)
                for dev in removed.attachedDevotions { players[enemy].graveyard.append(dev) }
                log("Thread locked! \(removed.card.name) was removed for violating Rule 3.")
            } else {
                log("No 4+ ATK hot takes on board—Moderator quietly lurks in the comments.")
            }
        case .buffOwnBoard(let a, let d, let draw):
            for i in players[caster].battlefield.indices {
                players[caster].battlefield[i].tempAtk += a
                players[caster].battlefield[i].tempDef += d
            }
            for _ in 0..<draw { drawCard(for: caster) }
            log("\(players[caster].name)’s Catholics gained +\(a)/+\(d) until end of turn\(draw > 0 ? " and drew \(draw)" : "").")
        case .debuffEnemyBoard(let a):
            for i in players[enemy].battlefield.indices {
                players[enemy].battlefield[i].tempAtk -= a
            }
            log("Enemy Catholics get -\(a) ATK until end of turn.")
        case .debuffTargetEnemy(let a):
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                players[enemy].battlefield[idx].tempAtk -= a
                log("\(players[enemy].battlefield[idx].card.name) gets -\(a) ATK until end of turn.")
            }
        case .buffTargetOwn(let a, let d, let zeal):
            if let tid = targetID, let idx = players[caster].battlefield.firstIndex(where: { $0.id == tid }) {
                players[caster].battlefield[idx].tempAtk += a
                players[caster].battlefield[idx].tempDef += d
                if zeal {
                    players[caster].battlefield[idx].tempKeywords.insert(.zeal)
                }
                log("\(players[caster].battlefield[idx].card.name) gets +\(a)/+\(d)\(zeal ? " and Zeal" : "") until end of turn!")
            }
        case .summonTokens(let count, let name, let atk, let def, let faction, let art):
            for _ in 0..<count {
                let tokenDef = CardDefinition(
                    id: "token_\(name.lowercased().replacingOccurrences(of: " ", with: "_"))",
                    name: name,
                    faction: faction,
                    kind: .catholic,
                    subtype: "Token",
                    cost: 0,
                    attack: atk,
                    defense: def,
                    artName: art,
                    rulesText: "Summoned Catholic token.",
                    flavorText: "“Just showed up for coffee & donuts and got drafted into the liturgy debate.”"
                )
                players[caster].battlefield.append(Permanent(card: tokenDef))
            }
            log("\(players[caster].name) summoned \(count)× \(name) (\(atk)/\(def)).")
        case .adjustPride(let delta):
            addPride(delta, to: caster)
        case .giveOpponentPride(let pride, let draw):
            addPride(pride, to: enemy)
            for _ in 0..<draw { drawCard(for: caster) }
            log("\(players[enemy].name) took the bait (+\(pride) Pride)\(draw > 0 ? "; \(players[caster].name) drew \(draw)" : "").")
        case .opponentDiscard(let n):
            discardRandom(n, from: enemy)
        case .boardWipeEnemy(let dmg, let heal):
            for i in players[enemy].battlefield.indices {
                players[enemy].battlefield[i].damageTaken += dmg
            }
            if heal > 0 { players[caster].morale += heal }
            log("\(sourceName) dealt \(dmg) damage to all enemy Catholics\(heal > 0 ? " and healed +\(heal) Morale" : "")!")
        case .tapAndDamageEnemy(let dmg):
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                players[enemy].battlefield[idx].isTapped = true
                players[enemy].battlefield[idx].damageTaken += dmg
                log("\(players[enemy].battlefield[idx].card.name) was tabled by subcommittee (tapped, \(dmg) dmg).")
            }
        case .tapAllAndDamageEnemy(let dmg):
            for i in players[enemy].battlefield.indices {
                players[enemy].battlefield[i].isTapped = true
                players[enemy].battlefield[i].damageTaken += dmg
            }
            log("\(sourceName) tapped all enemy Catholics and dealt \(dmg) damage to each!")
        case .untapOwnAndReducePride(let pride, let draw):
            for i in players[caster].battlefield.indices {
                players[caster].battlefield[i].isTapped = false
            }
            players[caster].pride = max(0, players[caster].pride - pride)
            for _ in 0..<draw { drawCard(for: caster) }
            log("\(players[caster].name) untapped all Catholics, shed \(pride) Pride, and drew \(draw).")
        case .modalApparition, .modalSynod:
            break
        case .healAndDraw(let morale, let draw):
            players[caster].morale += morale
            for _ in 0..<draw { drawCard(for: caster) }
            log("\(players[caster].name) gained +\(morale) Morale and drew \(draw).")
        case .damageAndHeal(let damage, let heal):
            dealMoraleDamage(damage, to: enemy, source: sourceName)
            players[caster].morale += heal
        case .reducePrideAndHeal(let pride, let heal):
            players[caster].pride = max(0, players[caster].pride - pride)
            players[caster].morale += heal
            log("\(players[caster].name) humbled themselves (-\(pride) Pride) and gained +\(heal) Morale.")
        case .reducePrideAndDraw(let pride, let draw):
            players[caster].pride = max(0, players[caster].pride - pride)
            for _ in 0..<draw { drawCard(for: caster) }
            log("\(players[caster].name) reduced Pride by \(pride) and drew \(draw).")
        case .bothDrawAndHeal(let heal):
            drawCard(for: caster)
            drawCard(for: enemy)
            players[caster].morale += heal
            log("Both players drew 1 card; \(players[caster].name) gained +\(heal) Morale.")
        case .drainAndDraw(let damage, let draw):
            dealMoraleDamage(damage, to: enemy, source: sourceName)
            for _ in 0..<draw { drawCard(for: caster) }
        }
    }

    func addPride(_ amount: Int, to playerIndex: Int) {
        players[playerIndex].pride = max(0, players[playerIndex].pride + amount)
        if players[playerIndex].pride >= 10 {
            players[playerIndex].pride = 0
            players[playerIndex].morale -= 3
            discardRandom(1, from: playerIndex)
            let roasts = [
                "HUMILITY CHECK! \(players[playerIndex].name) wrote a 900-word reply to a stranger on Reddit: -3 Morale & discard 1!",
                "HUMILITY CHECK! \(players[playerIndex].name)’s pastor reminded them they aren’t the Pope: -3 Morale & discard 1!",
                "HUMILITY CHECK! \(players[playerIndex].name) got ratio’d in the parish Facebook group: -3 Morale & discard 1!",
                "HUMILITY CHECK! \(players[playerIndex].name) forgot to pray and only argued rubrics: -3 Morale & discard 1!",
            ]
            announce(roasts.randomElement() ?? "HUMILITY CHECK! -3 Morale & discard 1!")
            checkWin()
        }
    }

    private func discardRandom(_ count: Int, from playerIndex: Int) {
        for _ in 0..<count {
            guard !players[playerIndex].hand.isEmpty else { break }
            let idx = Int.random(in: 0..<players[playerIndex].hand.count)
            let card = players[playerIndex].hand.remove(at: idx)
            players[playerIndex].graveyard.append(card.definition)
            log("\(players[playerIndex].name) discarded \(card.definition.name).")
        }
    }

    private func dealMoraleDamage(_ amount: Int, to playerIndex: Int, source: String) {
        guard amount > 0 else { return }
        players[playerIndex].morale -= amount
        log("\(source) dealt \(amount) Morale damage to \(players[playerIndex].name).")
    }

    private func cleanupDeadCatholics() {
        for pIdx in players.indices {
            let dead = players[pIdx].battlefield.filter { $0.remainingDef <= 0 }
            for d in dead {
                players[pIdx].graveyard.append(d.card)
                for dev in d.attachedDevotions { players[pIdx].graveyard.append(dev) }
                log("\(d.card.name) retired to the coffee & donuts hall.")
            }
            players[pIdx].battlefield.removeAll { $0.remainingDef <= 0 }
        }
    }

    private func checkWin() {
        if players[0].morale <= 0 && players[1].morale <= 0 {
            winnerIndex = activePlayerIndex
            announce("Mutual parish meltdown! \(players[activePlayerIndex].name) claims the parking lot!")
        } else if players[1].morale <= 0 {
            winnerIndex = 0
            announce("\(players[0].name) wins the Liturgy War!")
        } else if players[0].morale <= 0 {
            winnerIndex = 1
            announce("\(players[1].name) wins the Liturgy War!")
        }
    }

    func victoryHeadline(for winnerIndex: Int) -> String {
        guard players.indices.contains(winnerIndex) else { return "The parish debate is settled!" }
        let faction = players[winnerIndex].faction
        if faction == .traditionalist {
            let lines = [
                "The felt banners are in the dumpster and the choir is warming up the Kyriale.",
                "The 1924 marble altar rail has been rescued from the basement and reinstalled.",
                "Six beeswax candles lit, zero microphones plugged in, total Latin victory.",
            ]
            return lines[turnNumber % lines.count]
        } else {
            let lines = [
                "The acoustic guitar is plugged in, the chairs are in a circle, and Susan has the mic.",
                "A 47-page listening-session summary has been ratified by unanimous committee consensus.",
                "All five verses of ‘Gather Us In’ echoed across the parish gym in glorious triumph.",
            ]
            return lines[turnNumber % lines.count]
        }
    }

    // MARK: - Phase Progression & Combat
    func advancePhase() {
        guard winnerIndex == nil else { return }
        pendingAction = .none

        switch phase {
        case .main1:
            let hasAttackers = players[activePlayerIndex].battlefield.contains { $0.canAttack }
            if hasAttackers {
                phase = .declareAttackers
                selectedAttackers = []
                statusBanner = "Tap ready Catholics to attack (or tap All), then tap Attack!"
            } else {
                endTurn()
            }

        case .declareAttackers:
            if selectedAttackers.isEmpty {
                phase = .main2
                statusBanner = "No attackers declared. Second Main Phase."
                return
            }
            // Tap non-Steadfast attackers
            for i in players[activePlayerIndex].battlefield.indices {
                let perm = players[activePlayerIndex].battlefield[i]
                if selectedAttackers.contains(perm.id) && !perm.allKeywords.contains(.steadfast) {
                    players[activePlayerIndex].battlefield[i].isTapped = true
                }
            }
            let defenderCanBlock = players[defendingPlayerIndex].battlefield.contains { $0.canBlock }
            if !defenderCanBlock {
                resolveCombatDamage(cameFromBlockers: false)
            } else if mode == .vsAI && defendingPlayerIndex == 1 {
                assignAIBlockers()
                resolveCombatDamage(cameFromBlockers: false)
            } else {
                phase = .declareBlockers
                blockerAssignments = [:]
                selectedBlockerID = nil
                if mode == .passAndPlay {
                    showPassCurtain = true
                }
                statusBanner = "\(players[defendingPlayerIndex].name): Tap your Catholic, then an Attacker to block!"
            }

        case .declareBlockers:
            resolveCombatDamage(cameFromBlockers: true)

        case .main2:
            endTurn()
        }
    }

    func toggleAttacker(_ id: UUID) {
        guard phase == .declareAttackers else { return }
        guard let perm = players[activePlayerIndex].battlefield.first(where: { $0.id == id }), perm.canAttack else { return }
        if selectedAttackers.contains(id) {
            selectedAttackers.remove(id)
        } else {
            selectedAttackers.insert(id)
        }
    }

    func toggleAllAttackers() {
        guard phase == .declareAttackers else { return }
        let readyIDs = Set(players[activePlayerIndex].battlefield.filter { $0.canAttack }.map(\.id))
        if selectedAttackers == readyIDs {
            selectedAttackers.removeAll()
        } else {
            selectedAttackers = readyIDs
        }
    }

    func tapBlockerCandidate(_ blockerID: UUID) {
        guard phase == .declareBlockers else { return }
        guard let perm = players[defendingPlayerIndex].battlefield.first(where: { $0.id == blockerID }), perm.canBlock else { return }
        if let existingAttacker = blockerAssignments.first(where: { $0.value == blockerID })?.key {
            blockerAssignments.removeValue(forKey: existingAttacker)
        }
        selectedBlockerID = (selectedBlockerID == blockerID) ? nil : blockerID
    }

    func tapAttackerToBlock(_ attackerID: UUID) {
        guard phase == .declareBlockers, selectedAttackers.contains(attackerID) else { return }
        if let blockerID = selectedBlockerID {
            blockerAssignments[attackerID] = blockerID
            selectedBlockerID = nil
        } else {
            blockerAssignments.removeValue(forKey: attackerID)
        }
    }

    /// Deterministic 1-based combat pair badge for paired attackers and blockers
    func combatPairNumber(for permanentID: UUID) -> Int? {
        guard !blockerAssignments.isEmpty, players.indices.contains(activePlayerIndex) else { return nil }
        let orderedPairedAttackers = players[activePlayerIndex].battlefield
            .map(\.id)
            .filter { blockerAssignments[$0] != nil }
        for (idx, atkID) in orderedPairedAttackers.enumerated() {
            if atkID == permanentID || blockerAssignments[atkID] == permanentID {
                return idx + 1
            }
        }
        return nil
    }

    private func assignAIBlockers() {
        blockerAssignments = [:]
        var availableBlockers = players[1].battlefield.filter { $0.canBlock }.sorted { $0.effectiveDef > $1.effectiveDef }
        let attackers = players[0].battlefield.filter { selectedAttackers.contains($0.id) }.sorted { $0.effectiveAtk > $1.effectiveAtk }
        let totalIncoming = attackers.reduce(0) { $0 + $1.effectiveAtk }
        var remainingDamage = totalIncoming

        for atk in attackers {
            guard !availableBlockers.isEmpty else { break }
            let mustBlock = remainingDamage >= players[1].morale || atk.effectiveAtk >= 4
            if let goodIdx = availableBlockers.firstIndex(where: { blk in
                let blkFirst = blk.allKeywords.contains(.scrupulous) && !atk.allKeywords.contains(.scrupulous)
                let blkKillsFirst = blkFirst && blk.effectiveAtk >= atk.remainingDef
                let blkSurvives = blk.remainingDef > atk.effectiveAtk
                let goodTrade = blk.effectiveAtk >= atk.remainingDef && blk.card.cost <= atk.card.cost
                return blkKillsFirst || blkSurvives || goodTrade
            }) {
                let blocker = availableBlockers.remove(at: goodIdx)
                blockerAssignments[atk.id] = blocker.id
                remainingDamage -= atk.effectiveAtk
            } else if mustBlock {
                // Chump-block with lowest-value blocker to survive
                let chumpIdx = availableBlockers.indices.min(by: { availableBlockers[$0].card.cost < availableBlockers[$1].card.cost }) ?? 0
                let blocker = availableBlockers.remove(at: chumpIdx)
                blockerAssignments[atk.id] = blocker.id
                remainingDamage -= atk.effectiveAtk
            }
        }
    }

    func resolveCombatDamage(cameFromBlockers: Bool = false) {
        let atkIdx = activePlayerIndex
        let defIdx = defendingPlayerIndex
        var totalMoraleDealt = 0

        for attackerID in selectedAttackers {
            guard let aPos = players[atkIdx].battlefield.firstIndex(where: { $0.id == attackerID }) else { continue }
            let attacker = players[atkIdx].battlefield[aPos]

            if let blockerID = blockerAssignments[attackerID],
               let bPos = players[defIdx].battlefield.firstIndex(where: { $0.id == blockerID }) {
                let blocker = players[defIdx].battlefield[bPos]
                let aFirst = attacker.allKeywords.contains(.scrupulous)
                let bFirst = blocker.allKeywords.contains(.scrupulous)

                if aFirst && !bFirst {
                    players[defIdx].battlefield[bPos].damageTaken += attacker.effectiveAtk
                    if attacker.allKeywords.contains(.charismatic) { players[atkIdx].morale += attacker.effectiveAtk }
                    if players[defIdx].battlefield[bPos].remainingDef > 0 {
                        players[atkIdx].battlefield[aPos].damageTaken += blocker.effectiveAtk
                        if blocker.allKeywords.contains(.charismatic) { players[defIdx].morale += blocker.effectiveAtk }
                    }
                } else if bFirst && !aFirst {
                    players[atkIdx].battlefield[aPos].damageTaken += blocker.effectiveAtk
                    if blocker.allKeywords.contains(.charismatic) { players[defIdx].morale += blocker.effectiveAtk }
                    if players[atkIdx].battlefield[aPos].remainingDef > 0 {
                        players[defIdx].battlefield[bPos].damageTaken += attacker.effectiveAtk
                        if attacker.allKeywords.contains(.charismatic) { players[atkIdx].morale += attacker.effectiveAtk }
                    }
                } else {
                    players[defIdx].battlefield[bPos].damageTaken += attacker.effectiveAtk
                    players[atkIdx].battlefield[aPos].damageTaken += blocker.effectiveAtk
                    if attacker.allKeywords.contains(.charismatic) { players[atkIdx].morale += attacker.effectiveAtk }
                    if blocker.allKeywords.contains(.charismatic) { players[defIdx].morale += blocker.effectiveAtk }
                }
                log("\(attacker.card.name) debated \(blocker.card.name) in the vestibule!")
            } else {
                let dmg = attacker.effectiveAtk
                totalMoraleDealt += dmg
                dealMoraleDamage(dmg, to: defIdx, source: attacker.card.name)
                if attacker.allKeywords.contains(.charismatic) {
                    players[atkIdx].morale += dmg
                    log("\(attacker.card.name) restored +\(dmg) Morale (Charismatic).")
                }
            }
        }

        selectedAttackers = []
        blockerAssignments = [:]
        selectedBlockerID = nil
        cleanupDeadCatholics()
        checkWin()

        if winnerIndex == nil {
            phase = .main2
            if mode == .passAndPlay && cameFromBlockers {
                showPassCurtain = true
            }
            if mode == .vsAI && activePlayerIndex == 1 {
                Task { @MainActor in
                    await self.finishAIMain2()
                }
            } else if totalMoraleDealt > 0 {
                statusBanner = "Combat dealt \(totalMoraleDealt) Morale damage! Second Main Phase."
            } else {
                statusBanner = "Combat resolved in the narthex. Second Main Phase."
            }
        }
    }

    func endTurn() {
        guard winnerIndex == nil else { return }
        for pIdx in players.indices {
            for i in players[pIdx].battlefield.indices {
                players[pIdx].battlefield[i].damageTaken = 0
                players[pIdx].battlefield[i].tempAtk = 0
                players[pIdx].battlefield[i].tempDef = 0
                players[pIdx].battlefield[i].tempKeywords.removeAll()
            }
        }

        selectedAttackers = []
        blockerAssignments = [:]
        selectedBlockerID = nil
        pendingAction = .none

        activePlayerIndex = activePlayerIndex == 0 ? 1 : 0
        if activePlayerIndex == 0 { turnNumber += 1 }
        phase = .main1

        // Untap step
        players[activePlayerIndex].playedSanctuaryThisTurn = false
        for i in players[activePlayerIndex].sanctuaries.indices {
            players[activePlayerIndex].sanctuaries[i].isTapped = false
        }
        for i in players[activePlayerIndex].battlefield.indices {
            players[activePlayerIndex].battlefield[i].isTapped = false
            players[activePlayerIndex].battlefield[i].summoningSick = false
        }

        // Draw step
        drawCard(for: activePlayerIndex)
        guard winnerIndex == nil else { return }

        announce("Turn \(turnNumber) — \(players[activePlayerIndex].name)’s Turn")

        if mode == .passAndPlay {
            showPassCurtain = true
        } else if mode == .vsAI && activePlayerIndex == 1 {
            Task { @MainActor in
                await self.runAITurn()
            }
        }
    }

    // MARK: - Smart AI Turn
    private func runAITurn() async {
        isAIThinking = true
        defer { isAIThinking = false }

        try? await Task.sleep(nanoseconds: 480_000_000)
        guard winnerIndex == nil, activePlayerIndex == 1 else { return }

        // 1. Play a Sanctuary if available (prefer healing sanctuaries first)
        if let sanct = players[1].hand
            .filter({ $0.definition.kind == .sanctuary })
            .sorted(by: { ($0.definition.effect != .none ? 1 : 0) > ($1.definition.effect != .none ? 1 : 0) })
            .first {
            _ = playCard(instanceID: sanct.id, by: 1, targetID: nil)
            try? await Task.sleep(nanoseconds: 420_000_000)
        }

        // 2. Play scored high-value cards during Main 1
        await playAISmartCards(allowCombatBuffs: true)
        guard winnerIndex == nil, activePlayerIndex == 1 else { return }

        // 3. Declare Attackers smartly
        let ready = players[1].battlefield.filter { $0.canAttack }
        let playerBlockers = players[0].battlefield.filter { $0.canBlock }
        let maxEnemyAtk = playerBlockers.map(\.effectiveAtk).max() ?? 0
        let maxEnemyDef = playerBlockers.map(\.remainingDef).max() ?? 0
        let totalReadyAtk = ready.reduce(0) { $0 + $1.effectiveAtk }
        let wideBoard = ready.count > playerBlockers.count
        let lethalPush = totalReadyAtk >= players[0].morale && playerBlockers.count < ready.count

        var chosen: Set<UUID> = []
        for perm in ready {
            let unopposed = playerBlockers.isEmpty
            let survives = perm.remainingDef > maxEnemyAtk
            let firstStrikeWins = perm.allKeywords.contains(.scrupulous) && perm.effectiveAtk >= maxEnemyDef
            let favorableTrade = perm.effectiveAtk >= maxEnemyDef && perm.card.cost <= 2
            let steadfastSafe = perm.allKeywords.contains(.steadfast) && (perm.remainingDef > maxEnemyAtk || wideBoard)
            if unopposed || lethalPush || survives || firstStrikeWins || favorableTrade || steadfastSafe || (wideBoard && perm.effectiveAtk >= 2) {
                chosen.insert(perm.id)
            }
        }

        if chosen.isEmpty {
            endTurn()
            return
        }

        phase = .declareAttackers
        selectedAttackers = chosen
        for i in players[1].battlefield.indices {
            if chosen.contains(players[1].battlefield[i].id) && !players[1].battlefield[i].allKeywords.contains(.steadfast) {
                players[1].battlefield[i].isTapped = true
            }
        }

        announce("AI attacks with \(chosen.count) Catholic\(chosen.count == 1 ? "" : "s")!")
        try? await Task.sleep(nanoseconds: 480_000_000)

        let playerCanBlock = players[0].battlefield.contains { $0.canBlock }
        if playerCanBlock {
            phase = .declareBlockers
            blockerAssignments = [:]
            selectedBlockerID = nil
            statusBanner = "Tap your Catholic, then an AI Attacker to block—or tap Resolve!"
        } else {
            resolveCombatDamage(cameFromBlockers: false)
        }
    }

    private func finishAIMain2() async {
        isAIThinking = true
        defer { isAIThinking = false }
        try? await Task.sleep(nanoseconds: 380_000_000)
        guard winnerIndex == nil, activePlayerIndex == 1, phase == .main2 else { return }
        await playAISmartCards(allowCombatBuffs: false)
        guard winnerIndex == nil, activePlayerIndex == 1 else { return }
        endTurn()
    }

    private func playAISmartCards(allowCombatBuffs: Bool) async {
        var safety = 0
        while safety < 6 && winnerIndex == nil && activePlayerIndex == 1 {
            safety += 1
            let candidates = players[1].hand
                .filter { $0.definition.kind != .sanctuary && canPlay($0, for: 1) }
                .map { (inst: $0, score: scoreAICard($0.definition, allowCombatBuffs: allowCombatBuffs)) }
                .filter { $0.score > 0 }
                .sorted { $0.score > $1.score }

            guard let pick = candidates.first?.inst else { break }

            if pick.definition.effect == .modalApparition {
                if spendGrace(pick.definition.cost, for: 1), removeCardFromHand(pick.id, for: 1) {
                    players[1].graveyard.append(pick.definition)
                    if players[0].hand.count >= 2 && players[1].pride >= 7 {
                        discardRandom(2, from: 0)
                        announce("AI sparked \(pick.definition.name): You discard 2 cards!")
                    } else {
                        dealMoraleDamage(3, to: 0, source: pick.definition.name)
                        addPride(3, to: 1)
                        announce("AI livestreamed \(pick.definition.name): 3 damage & +3 Pride!")
                    }
                    checkWin()
                }
            } else if pick.definition.effect == .modalSynod {
                if spendGrace(pick.definition.cost, for: 1), removeCardFromHand(pick.id, for: 1) {
                    players[1].graveyard.append(pick.definition)
                    if players[0].pride >= 7 || (players[1].morale >= 14 && players[0].hand.count >= 2) {
                        addPride(3, to: 0)
                        discardRandom(1, from: 0)
                        announce("AI circulated \(pick.definition.name): You gain +3 Pride & discard 1!")
                    } else {
                        players[1].morale += 3
                        drawCard(for: 1)
                        drawCard(for: 1)
                        announce("AI ratified \(pick.definition.name): +3 Morale & drew 2!")
                    }
                    checkWin()
                }
            } else {
                let targetID = pickBestAITarget(for: pick.definition)
                _ = playCard(instanceID: pick.id, by: 1, targetID: targetID)
            }
            try? await Task.sleep(nanoseconds: 450_000_000)
        }
    }

    private func scoreAICard(_ def: CardDefinition, allowCombatBuffs: Bool) -> Int {
        // Avoid self-triggering a lethal Humility Check unless it wins the game
        if def.prideDelta > 0 && players[1].pride + def.prideDelta >= 10 && players[1].morale <= 4 {
            return -10
        }

        let readyAttackers = players[1].battlefield.filter { $0.canAttack }.count
        let enemyBoard = players[0].battlefield.count

        switch def.effect {
        case .buffOwnBoard(_, _, let draw):
            if !allowCombatBuffs { return draw > 0 ? 15 : 0 }
            return readyAttackers >= 2 ? 55 + readyAttackers * 10 : (draw > 0 && readyAttackers == 1 ? 30 : 0)
        case .buffTargetOwn(_, _, let zeal):
            if !allowCombatBuffs { return 0 }
            let hasSick = players[1].battlefield.contains { $0.summoningSick && !$0.isTapped }
            if zeal && hasSick { return 55 }
            return readyAttackers >= 1 ? 45 : 0
        case .reducePrideAndHeal(let pride, _):
            if players[1].pride < 3 && players[1].morale >= 18 { return 0 }
            return 35 + min(pride, players[1].pride) * 12 + max(0, 16 - players[1].morale) * 4
        case .untapOwnAndReducePride:
            let tappedOwn = players[1].battlefield.filter { $0.isTapped }.count
            if tappedOwn == 0 && players[1].pride < 3 { return 15 }
            return 45 + tappedOwn * 15 + players[1].pride * 5
        case .boardWipeEnemy, .tapAllAndDamageEnemy:
            if enemyBoard == 0 { return 0 }
            return 45 + enemyBoard * 18
        case .destroyEnemyCatholic, .destroyHighAtkEnemy, .damageEnemyCatholic, .tapAndDamageEnemy:
            if def.kind == .catholic {
                let hasTarget = !validTargetIDs(for: def, caster: 1).isEmpty
                return 60 + def.cost * 8 + (hasTarget ? 35 : 0)
            }
            return enemyBoard > 0 ? 75 + def.cost * 5 : 0
        case .giveOpponentPride(let pride, _):
            return 50 + (players[0].pride + pride >= 10 ? 45 : pride * 6)
        default:
            break
        }

        switch def.kind {
        case .catholic:
            return 65 + def.cost * 10
        case .devotion:
            return players[1].battlefield.isEmpty ? 0 : 48 + def.cost * 6
        case .argument, .decree, .scandal:
            return 42 + def.cost * 8
        case .sanctuary:
            return 100
        }
    }

    private func pickBestAITarget(for def: CardDefinition) -> UUID? {
        switch def.targetRequirement {
        case .none: return nil
        case .ownCatholic:
            if case .buffTargetOwn(_, _, let zeal) = def.effect, zeal {
                if let sick = players[1].battlefield.filter({ $0.summoningSick && !$0.isTapped }).max(by: { $0.effectiveAtk < $1.effectiveAtk }) {
                    return sick.id
                }
            }
            return players[1].battlefield.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        case .enemyCatholic:
            let valid = validTargetIDs(for: def, caster: 1)
            return players[0].battlefield.filter { valid.contains($0.id) }.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        case .anyCatholic:
            return players[0].battlefield.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        }
    }

    // MARK: - Satirical Banter Engine
    private func openingQuip(p1Faction: Faction, p2Faction: Faction) -> String {
        if p1Faction != p2Faction {
            return "The Liturgical Debate begins! Incense vs. acoustic guitar—both parishes start at 20 Morale."
        }
        return "Intra-faction schism! Two \(p1Faction.shortName) parishes start at 20 Morale."
    }

    private func sanctuaryBanter(_ def: CardDefinition, playerName: String, totalGrace: Int) -> String {
        switch def.id {
        case "trad_stone_chapel":
            return "\(playerName) built a 1962 Stone Chapel (\(totalGrace) Grace). Zero carpet detected."
        case "trad_smells_bells":
            return "\(playerName) lit the Oratory of Smells & Bells (\(totalGrace) Grace). Haze advisory!"
        case "mod_felt_sanctuary":
            return "\(playerName) hung a Felt-Banner Sanctuary (\(totalGrace) Grace). Glue gun still warm."
        case "mod_guitar_gym":
            return "\(playerName) set up folding chairs in the Parish Gym (\(totalGrace) Grace)."
        case "neu_cathedral":
            return "\(playerName) claimed the Cathedral Basilica (\(totalGrace) Grace). Both sides approve."
        default:
            return "\(playerName) established \(def.name) (\(totalGrace) Grace)."
        }
    }

    private func cardBanter(_ def: CardDefinition, casterName: String, stats: String?) -> String {
        switch def.id {
        case "trad_sspx_dad":
            return "\(casterName)’s SSPX Chapel Dad (\(stats ?? "4/3")) just parked his 12-passenger van!"
        case "mod_susan":
            return "Susan (\(stats ?? "3/4")): “We’ve done it this way since 1974, sweetheart.”"
        case "mod_media_bishop":
            return "Media-Studio Bishop (\(stats ?? "3/4")) adjusts the key light and cites Bob Dylan!"
        case "trad_youtube_apologist":
            return "YouTube Apologist (\(stats ?? "3/4")) just went live with a 3-hour breakdown!"
        case "neu_reddit_mod":
            return "r/Catholicism Mod (\(stats ?? "2/4")): “Locking this thread. Remember Rule 3.”"
        case "neu_byzantine":
            return "Byzantine Observer (\(stats ?? "3/3")) sips tea while Latin-rite Twitter melts down."
        case "mod_gather_us_in":
            return "\(casterName) launched ‘Gather Us In’—all five verses, no mercy!"
        case "trad_livestream_breakdown":
            return "\(casterName) dropped a 3-Hour Livestream Breakdown with glowing red arrows!"
        case "neu_mortal_sin_post":
            return "\(casterName) posted “Is This a Mortal Sin?” at 1:47 AM—42 replies incoming!"
        case "neu_chancery_memo":
            return "Chancery Memo issued in passive voice—everybody freeze!"
        case "mod_beige_renovation":
            return "Wreckovation! \(casterName) painted the whole sanctuary Suburban Oat Beige!"
        case "trad_rupture":
            return "\(casterName) unleashed The Rupture Hermeneutic! Eyebrows furrowed to maximum!"
        default:
            if let stats {
                return "\(casterName) summoned \(def.name) (\(stats))."
            }
            return "\(casterName) cast \(def.name)!"
        }
    }
}
