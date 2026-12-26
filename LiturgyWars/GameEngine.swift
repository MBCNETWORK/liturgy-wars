import Foundation
import SwiftUI

enum PendingAction: Equatable {
    case none
    case selectTarget(cardInstanceID: UUID, card: CardDefinition)
    case modalApparition(cardInstanceID: UUID, card: CardDefinition)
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
        battleLog = ["The Liturgical Debate begins! Both parishes start at 20 Morale."]

        for _ in 0..<7 {
            drawCard(for: 0, silent: true)
            drawCard(for: 1, silent: true)
        }
        // Guarantee at least 2 sanctuaries in opening hand so no player gets stuck Turn 1
        ensureOpeningSanctuaries(for: 0)
        ensureOpeningSanctuaries(for: 1)

        announce("Turn 1 — \(players[0].name)’s Main Phase")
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
        if battleLog.count > 60 { battleLog.removeLast() }
    }

    func announce(_ message: String) {
        statusBanner = message
        log(message)
    }

    func drawCard(for playerIndex: Int, silent: Bool = false) {
        guard players.indices.contains(playerIndex), winnerIndex == nil else { return }
        if players[playerIndex].library.isEmpty {
            winnerIndex = playerIndex == 0 ? 1 : 0
            announce("\(players[playerIndex].name) ran out of arguments! \(players[winnerIndex!].name) wins!")
            return
        }
        let card = players[playerIndex].library.removeFirst()
        if players[playerIndex].hand.count < 10 {
            players[playerIndex].hand.append(card)
            if !silent { log("\(players[playerIndex].name) drew a card.") }
        } else {
            players[playerIndex].graveyard.append(card.definition)
            if !silent { log("\(players[playerIndex].name)’s hand is full; milled \(card.definition.name).") }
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
        switch def.targetRequirement {
        case .none:
            return true
        case .ownCatholic:
            return !players[playerIndex].battlefield.isEmpty
        case .enemyCatholic:
            let enemyIdx = playerIndex == 0 ? 1 : 0
            if case .destroyEnemyCatholic(let maxDef) = def.effect, let maxDef {
                return players[enemyIdx].battlefield.contains { $0.effectiveDef <= maxDef }
            }
            if case .destroyHighAtkEnemy(let minAtk) = def.effect {
                return players[enemyIdx].battlefield.contains { $0.effectiveAtk >= minAtk }
            }
            return !players[enemyIdx].battlefield.isEmpty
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

        if def.targetRequirement != .none {
            // Auto-resolve if only 1 valid target exists
            let validTargets = validTargetIDs(for: def, caster: playerIndex)
            if validTargets.count == 1, let onlyID = validTargets.first {
                playCard(instanceID: instance.id, by: playerIndex, targetID: onlyID)
            } else {
                pendingAction = .selectTarget(cardInstanceID: instance.id, card: def)
                statusBanner = "Tap a target Catholic for \(def.name)"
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
            announce("\(players[caster].name) played \(def.name): 3 damage & +3 Pride!")
        } else {
            discardRandom(2, from: enemy)
            announce("\(players[caster].name) played \(def.name): \(players[enemy].name) discards 2!")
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
            log("\(players[caster].name) established \(def.name) (\(players[caster].totalGrace) Grace).")
            applyEffect(def.effect, caster: caster, targetID: nil, sourceName: def.name)
            return true
        }

        guard spendGrace(def.cost, for: caster) else { return false }
        players[caster].hand.remove(at: handIdx)

        switch def.kind {
        case .catholic:
            var perm = Permanent(card: def)
            if def.id == "trad_sspx_dad" && players[caster].sanctuaries.contains(where: { $0.card.subtype == "Latin Sanctuary" }) {
                perm.bonusAtk += 2
            }
            players[caster].battlefield.append(perm)
            announce("\(players[caster].name) summoned \(def.name) (\(perm.effectiveAtk)/\(perm.effectiveDef)).")
            applyEffect(def.effect, caster: caster, targetID: targetID, sourceName: def.name)
            if def.prideDelta != 0 { addPride(def.prideDelta, to: caster) }

        case .devotion:
            if let tid = targetID, let idx = players[caster].battlefield.firstIndex(where: { $0.id == tid }) {
                let hadTwo = players[caster].totalDevotionsControlled >= 2
                players[caster].battlefield[idx].attachedDevotions.append(def)
                announce("\(players[caster].name) equipped \(def.name) onto \(players[caster].battlefield[idx].card.name).")
                if def.id == "trad_fifteen_scapulars" && hadTwo {
                    drawCard(for: caster)
                    addPride(2, to: caster)
                    log("Expansion Pack triggered: Drew 1 card & +2 Pride!")
                } else if def.prideDelta != 0 {
                    addPride(def.prideDelta, to: caster)
                }
            } else {
                players[caster].graveyard.append(def)
            }

        case .argument, .decree, .scandal:
            players[caster].graveyard.append(def)
            announce("\(players[caster].name) cast \(def.name)!")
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
                log("\(removed.card.name) was sent to the parking lot!")
            }
        case .destroyHighAtkEnemy:
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                let removed = players[enemy].battlefield.remove(at: idx)
                players[enemy].graveyard.append(removed.card)
                log("Thread locked! \(removed.card.name) was removed.")
            }
        case .buffOwnBoard(let a, let d):
            for i in players[caster].battlefield.indices {
                players[caster].battlefield[i].tempAtk += a
                players[caster].battlefield[i].tempDef += d
            }
            if sourceName == "Ad Orientem Reorientation" { drawCard(for: caster) }
            log("\(players[caster].name)’s Catholics gained +\(a)/+\(d) until end of turn.")
        case .debuffEnemyBoard(let a):
            for i in players[enemy].battlefield.indices {
                players[enemy].battlefield[i].tempAtk -= a
            }
            log("Enemy Catholics get -\(a) ATK this turn.")
        case .debuffTargetEnemy(let a):
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                players[enemy].battlefield[idx].tempAtk -= a
                log("\(players[enemy].battlefield[idx].card.name) gets -\(a) ATK this turn.")
            }
        case .buffTargetOwn(let a, let d, let zeal):
            if let tid = targetID, let idx = players[caster].battlefield.firstIndex(where: { $0.id == tid }) {
                players[caster].battlefield[idx].tempAtk += a
                players[caster].battlefield[idx].tempDef += d
                if zeal {
                    players[caster].battlefield[idx].summoningSick = false
                    players[caster].battlefield[idx].extraKeywords.append(.zeal)
                }
                log("\(players[caster].battlefield[idx].card.name) gets +\(a)/+\(d)!")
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
                    flavorText: "“Here for the potluck and the debate.”"
                )
                players[caster].battlefield.append(Permanent(card: tokenDef))
            }
            log("\(players[caster].name) summoned \(count)× \(name) (\(atk)/\(def)).")
        case .adjustPride(let delta):
            addPride(delta, to: caster)
        case .opponentDiscard(let n):
            discardRandom(n, from: enemy)
        case .boardWipeEnemy(let dmg):
            for i in players[enemy].battlefield.indices {
                players[enemy].battlefield[i].damageTaken += dmg
            }
            if sourceName == "Beige Carpet Renovation" { players[caster].morale += 3 }
            log("\(sourceName) dealt \(dmg) damage to all enemy Catholics!")
        case .tapAndDamageEnemy(let dmg):
            if let tid = targetID, let idx = players[enemy].battlefield.firstIndex(where: { $0.id == tid }) {
                players[enemy].battlefield[idx].isTapped = true
                players[enemy].battlefield[idx].damageTaken += dmg
                log("\(players[enemy].battlefield[idx].card.name) was tapped by committee and took \(dmg) damage.")
            }
        case .modalApparition:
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
            announce("HUMILITY CHECK! \(players[playerIndex].name) hit 10 Pride: -3 Morale & discarded 1!")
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
                log("\(d.card.name) retired from the debate.")
            }
            players[pIdx].battlefield.removeAll { $0.remainingDef <= 0 }
        }
    }

    private func checkWin() {
        if players[0].morale <= 0 && players[1].morale <= 0 {
            winnerIndex = activePlayerIndex
            announce("Mutual schism! \(players[activePlayerIndex].name) claims victory!")
        } else if players[1].morale <= 0 {
            winnerIndex = 0
            announce("\(players[0].name) wins the Liturgy War!")
        } else if players[0].morale <= 0 {
            winnerIndex = 1
            announce("\(players[1].name) wins the Liturgy War!")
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
                statusBanner = "Tap ready Catholics to attack, then tap Attack!"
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
                resolveCombatDamage()
            } else if mode == .vsAI && defendingPlayerIndex == 1 {
                assignAIBlockers()
                resolveCombatDamage()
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
            resolveCombatDamage()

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

    func tapBlockerCandidate(_ blockerID: UUID) {
        guard phase == .declareBlockers else { return }
        guard let perm = players[defendingPlayerIndex].battlefield.first(where: { $0.id == blockerID }), perm.canBlock else { return }
        // If already blocking someone, unassign it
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

    private func assignAIBlockers() {
        blockerAssignments = [:]
        var availableBlockers = players[1].battlefield.filter { $0.canBlock }.sorted { $0.effectiveDef > $1.effectiveDef }
        let attackers = players[0].battlefield.filter { selectedAttackers.contains($0.id) }.sorted { $0.effectiveAtk > $1.effectiveAtk }

        for atk in attackers {
            guard !availableBlockers.isEmpty else { break }
            // Prefer a blocker that survives or trades evenly, or always block if lethal
            let lethalThreat = atk.effectiveAtk >= players[1].morale
            if let goodIdx = availableBlockers.firstIndex(where: { $0.effectiveDef > atk.effectiveAtk || ($0.effectiveAtk >= atk.remainingDef && $0.card.cost <= atk.card.cost) }) {
                let blocker = availableBlockers.remove(at: goodIdx)
                blockerAssignments[atk.id] = blocker.id
            } else if lethalThreat {
                let blocker = availableBlockers.removeFirst()
                blockerAssignments[atk.id] = blocker.id
            }
        }
    }

    func resolveCombatDamage() {
        let atkIdx = activePlayerIndex
        let defIdx = defendingPlayerIndex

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
                log("\(attacker.card.name) clashed with \(blocker.card.name)!")
            } else {
                let dmg = attacker.effectiveAtk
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
            if mode == .vsAI && activePlayerIndex == 1 {
                // AI finishes turn automatically after combat
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    self.endTurn()
                }
            } else {
                statusBanner = "Combat resolved. Second Main Phase."
            }
        }
    }

    func endTurn() {
        guard winnerIndex == nil else { return }
        // Clear end-of-turn buffs & heal surviving Catholics
        for pIdx in players.indices {
            for i in players[pIdx].battlefield.indices {
                players[pIdx].battlefield[i].damageTaken = 0
                players[pIdx].battlefield[i].tempAtk = 0
                players[pIdx].battlefield[i].tempDef = 0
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

        try? await Task.sleep(nanoseconds: 500_000_000)
        guard winnerIndex == nil, activePlayerIndex == 1 else { return }

        // 1. Play a Sanctuary if available
        if let sanct = players[1].hand.first(where: { $0.definition.kind == .sanctuary }) {
            _ = playCard(instanceID: sanct.id, by: 1, targetID: nil)
            try? await Task.sleep(nanoseconds: 450_000_000)
        }

        // 2. Play highest-value affordable cards (Catholics, Devotions, Spells)
        var safety = 0
        while safety < 6 && winnerIndex == nil && activePlayerIndex == 1 {
            safety += 1
            let playable = players[1].hand.filter { $0.definition.kind != .sanctuary && canPlay($0, for: 1) }
                .sorted { $0.definition.cost > $1.definition.cost }
            guard let pick = playable.first else { break }

            if pick.definition.effect == .modalApparition {
                if spendGrace(pick.definition.cost, for: 1), removeCardFromHand(pick.id, for: 1) {
                    players[1].graveyard.append(pick.definition)
                    if players[0].hand.count >= 2 && players[1].pride >= 7 {
                        discardRandom(2, from: 0)
                        announce("AI played \(pick.definition.name): You discard 2 cards!")
                    } else {
                        dealMoraleDamage(3, to: 0, source: pick.definition.name)
                        addPride(3, to: 1)
                        announce("AI played \(pick.definition.name): 3 damage & +3 Pride!")
                    }
                    checkWin()
                }
            } else {
                let targetID = pickBestAITarget(for: pick.definition)
                _ = playCard(instanceID: pick.id, by: 1, targetID: targetID)
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }

        guard winnerIndex == nil, activePlayerIndex == 1 else { return }

        // 3. Declare Attackers
        let ready = players[1].battlefield.filter { $0.canAttack }
        let playerMaxDef = players[0].battlefield.filter { $0.canBlock }.map(\.effectiveAtk).max() ?? 0
        var chosen: Set<UUID> = []
        for perm in ready {
            // Attack if unopposed, favorable, or aggressive
            if players[0].battlefield.filter({ $0.canBlock }).isEmpty || perm.effectiveAtk >= 2 || perm.effectiveDef > playerMaxDef || perm.allKeywords.contains(.steadfast) {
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
        try? await Task.sleep(nanoseconds: 500_000_000)

        let playerCanBlock = players[0].battlefield.contains { $0.canBlock }
        if playerCanBlock {
            phase = .declareBlockers
            blockerAssignments = [:]
            selectedBlockerID = nil
            statusBanner = "Tap your Catholic, then an AI Attacker to block—or tap Resolve!"
        } else {
            resolveCombatDamage()
        }
    }

    private func pickBestAITarget(for def: CardDefinition) -> UUID? {
        switch def.targetRequirement {
        case .none: return nil
        case .ownCatholic:
            return players[1].battlefield.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        case .enemyCatholic:
            let valid = validTargetIDs(for: def, caster: 1)
            return players[0].battlefield.filter { valid.contains($0.id) }.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        case .anyCatholic:
            return players[0].battlefield.max(by: { $0.effectiveAtk < $1.effectiveAtk })?.id
        }
    }
}
