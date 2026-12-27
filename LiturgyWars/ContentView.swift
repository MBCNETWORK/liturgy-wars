import SwiftUI

enum AppScreen {
    case home
    case battle
    case compendium
    case rules
}

struct ContentView: View {
    @EnvironmentObject var deckStore: DeckStore
    @StateObject private var engine = GameEngine()
    @State private var screen: AppScreen = .home
    @State private var chosenFaction: Faction = .traditionalist
    @State private var useCustomDeck: Bool = false

    var body: some View {
        ZStack {
            ManuscriptTheme.velvetBg.ignoresSafeArea()

            switch screen {
            case .home:
                HomeScreenView(
                    chosenFaction: $chosenFaction,
                    useCustomDeck: $useCustomDeck,
                    onPlayAI: {
                        let opp: Faction = chosenFaction == .traditionalist ? .modernist : .traditionalist
                        let custom = (useCustomDeck && deckStore.customDeckCards.count == 40) ? deckStore.customDeckCards : nil
                        engine.startNewGame(player1Faction: chosenFaction, player2Faction: opp, mode: .vsAI, customDeck: custom)
                        screen = .battle
                    },
                    onPassAndPlay: {
                        engine.startNewGame(player1Faction: .traditionalist, player2Faction: .modernist, mode: .passAndPlay)
                        screen = .battle
                    },
                    onCompendium: { screen = .compendium },
                    onRules: { screen = .rules }
                )

            case .battle:
                BattlefieldView(engine: engine, onExit: { screen = .home })

            case .compendium:
                CompendiumView(onBack: { screen = .home })

            case .rules:
                RulesScrollView(onBack: { screen = .home })
            }
        }
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--shot-battle") || args.contains("--shot-inspect") || args.contains("--shot-hand-long") || args.contains("--shot-hand-devotions") || args.contains("--shot-hand-devotions-2") {
                engine.startNewGame(player1Faction: .traditionalist, player2Faction: .modernist, mode: .vsAI)
                let tradSanc = CardCatalog.card(byID: "trad_stone_chapel") ?? CardCatalog.allCards[0]
                let modSanc = CardCatalog.card(byID: "mod_felt_sanctuary") ?? CardCatalog.allCards[0]
                engine.turnNumber = 4
                engine.phase = .main1
                engine.players[0].morale = 21
                engine.players[0].pride = 0
                engine.players[1].morale = 17
                engine.players[1].pride = 0
                engine.players[0].sanctuaries = (0..<3).map { _ in Permanent(card: tradSanc) }
                engine.players[1].sanctuaries = (0..<3).map { _ in
                    var s = Permanent(card: modSanc)
                    s.isTapped = true
                    return s
                }
                if let altar = CardCatalog.card(byID: "trad_altar_boy"),
                   let ribbon = CardCatalog.card(byID: "trad_ribbon_wrangler"),
                   let marble = CardCatalog.card(byID: "trad_marble_avatar") {
                    var p1 = Permanent(card: altar); p1.summoningSick = false
                    var p2 = Permanent(card: ribbon); p2.summoningSick = false
                    var p3 = Permanent(card: marble); p3.summoningSick = false
                    engine.players[0].battlefield = [p1, p2, p3]
                }
                if let peace = CardCatalog.card(byID: "mod_sign_of_peace") {
                    engine.players[1].battlefield = [Permanent(card: peace)]
                }
                let handIDs: [String]
                if args.contains("--shot-hand-long") {
                    handIDs = ["trad_fifteen_scapulars", "mod_synodal_document", "trad_marian_apparition", "trad_stone_chapel"]
                } else if args.contains("--shot-hand-devotions") {
                    handIDs = ["trad_fifteen_scapulars", "trad_thurible", "mod_studio_lighting", "neu_summa"]
                } else if args.contains("--shot-hand-devotions-2") {
                    handIDs = ["trad_baronius_missal", "trad_biretta", "mod_acoustic_guitar", "mod_felt_banner"]
                } else {
                    handIDs = ["trad_livestream_breakdown", "trad_stone_chapel", "trad_sspx_dad", "trad_stone_chapel"]
                }
                engine.players[0].hand = handIDs.compactMap { CardCatalog.card(byID: $0) }.map { CardInstance(definition: $0) }
                engine.players[1].hand = Array(repeating: CardInstance(definition: modSanc), count: 6)
                engine.players[0].library = Array(repeating: CardInstance(definition: tradSanc), count: 29)
                engine.players[1].library = Array(repeating: CardInstance(definition: modSanc), count: 29)
                engine.statusBanner = "Turn 4 — You (RadTrad)'s Turn"
                screen = .battle
            } else if args.contains("--shot-compendium")
                        || args.contains("--shot-compendium-sedevacantist")
                        || args.contains("--shot-compendium-gatekeeper")
                        || args.contains("--shot-compendium-coffee")
                        || args.contains("--shot-compendium-synod")
                        || args.contains("--shot-compendium-inclusive")
                        || args.contains("--shot-compendium-pastoral")
                        || args.contains("--shot-compendium-beige")
                        || args.contains("--shot-compendium-gym") {
                screen = .compendium
            } else if args.contains("--shot-rules") {
                screen = .rules
            }
        }
        #endif
    }
}

// MARK: - Home Screen
struct HomeScreenView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject var deckStore: DeckStore
    @Binding var chosenFaction: Faction
    @Binding var useCustomDeck: Bool
    let onPlayAI: () -> Void
    let onPassAndPlay: () -> Void
    let onCompendium: () -> Void
    let onRules: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Illuminated Title Banner
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "cross.fill")
                            .foregroundColor(ManuscriptTheme.goldMid)
                        Text("LITURGY WARS")
                            .font(.system(size: 30, weight: .black, design: .serif))
                            .foregroundStyle(ManuscriptTheme.goldGradient)
                            .tracking(1.5)
                        Image(systemName: "cross.fill")
                            .foregroundColor(ManuscriptTheme.goldMid)
                    }

                    Text("Radical Traditionalists  vs.  Modernists")
                        .font(.system(size: 13.5, weight: .semibold, design: .serif))
                        .italic()
                        .foregroundColor(ManuscriptTheme.parchmentLight)

                    Text("\(CardCatalog.allCards.count) Illuminated Cards • Turn-Based Strategy • 100% Offline")
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentDark)
                }
                .padding(.top, 12)

                // Featured Reference Trio Fan
                HStack(spacing: -18) {
                    featuredMiniCard("art_sspx_dad", title: "SSPX Dad", faction: .traditionalist)
                        .rotationEffect(.degrees(-8))
                        .offset(y: 6)
                    featuredMiniCard("art_susan", title: "Susan", faction: .modernist)
                        .zIndex(2)
                        .scaleEffect(1.06)
                    featuredMiniCard("art_theologian", title: "Theologian", faction: .neutral)
                        .rotationEffect(.degrees(8))
                        .offset(y: 6)
                }
                .padding(.vertical, 6)

                // Faction Picker Card
                VStack(spacing: 10) {
                    Text("CHOOSE YOUR FACTION")
                        .font(.system(size: 11, weight: .heavy, design: .serif))
                        .foregroundColor(ManuscriptTheme.goldLight)
                        .tracking(1.2)

                    HStack(spacing: 10) {
                        factionButton(
                            faction: .traditionalist,
                            title: "RadTrad",
                            subtitle: "Latin, Incense & Pride"
                        )
                        factionButton(
                            faction: .modernist,
                            title: "Modernist",
                            subtitle: "Guitars, Felt & Morale"
                        )
                    }

                    if deckStore.customDeckCards.count == 40 {
                        Toggle(isOn: $useCustomDeck) {
                            Text("Use My Custom 40-Card Deck")
                                .font(.system(size: 12.5, weight: .semibold, design: .serif))
                                .foregroundColor(ManuscriptTheme.parchmentLight)
                        }
                        .tint(ManuscriptTheme.goldMid)
                        .padding(.horizontal, 4)
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ManuscriptTheme.velvetCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(ManuscriptTheme.goldDark, lineWidth: 1.5)
                        )
                )

                // Main CTA Buttons
                VStack(spacing: 10) {
                    Button(action: onPlayAI) {
                        HStack {
                            Image(systemName: "flame.fill")
                            Text("Quick Duel vs. AI")
                                .font(.system(size: 17, weight: .bold, design: .serif))
                        }
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ManuscriptTheme.goldGradient)
                        )
                        .shadow(color: ManuscriptTheme.goldMid.opacity(0.35), radius: 6, y: 3)
                    }

                    Button(action: onPassAndPlay) {
                        HStack {
                            Image(systemName: "person.2.fill")
                            Text("2-Player Pass & Play")
                                .font(.system(size: 15, weight: .bold, design: .serif))
                        }
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Faction.traditionalist.primaryColor)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(ManuscriptTheme.goldMid, lineWidth: 1.5)
                                )
                        )
                    }

                    HStack(spacing: 10) {
                        Button(action: onCompendium) {
                            HStack(spacing: 6) {
                                Image(systemName: "rectangle.stack.fill")
                                Text("\(CardCatalog.allCards.count) Cards & Deck")
                                    .font(.system(size: 13.5, weight: .bold, design: .serif))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(ManuscriptTheme.velvetCard)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(ManuscriptTheme.goldMid, lineWidth: 1.2)
                                    )
                            )
                        }

                        Button(action: onRules) {
                            HStack(spacing: 6) {
                                Image(systemName: "scroll.fill")
                                Text("How to Play")
                                    .font(.system(size: 13.5, weight: .bold, design: .serif))
                            }
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(ManuscriptTheme.velvetCard)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(ManuscriptTheme.goldMid, lineWidth: 1.2)
                                    )
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, horizontalSizeClass == .regular ? 48 : 0)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func featuredMiniCard(_ art: String, title: String, faction: Faction) -> some View {
        VStack(spacing: 3) {
            CardArtView(
                artName: art,
                cornerRadius: 6,
                background: faction.secondaryColor,
                borderWidth: 1.5
            )
            .frame(width: 96, height: 74)

            Text(title)
                .font(.system(size: 10, weight: .bold, design: .serif))
                .foregroundColor(ManuscriptTheme.parchmentLight)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(faction.primaryColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(ManuscriptTheme.goldGradient, lineWidth: 2)
                )
        )
        .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
    }

    private func factionButton(faction: Faction, title: String, subtitle: String) -> some View {
        let selected = chosenFaction == faction
        return Button {
            chosenFaction = faction
        } label: {
            VStack(spacing: 4) {
                Image(systemName: faction.emblem)
                    .font(.system(size: 18))
                    .foregroundColor(selected ? ManuscriptTheme.goldLight : ManuscriptTheme.parchmentDark)
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)
                Text(subtitle)
                    .font(.system(size: 10, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? faction.primaryColor : Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(selected ? ManuscriptTheme.goldLight : ManuscriptTheme.goldDark.opacity(0.5), lineWidth: selected ? 2.2 : 1)
                    )
            )
        }
    }
}

// MARK: - Battlefield View
struct BattlefieldView: View {
    @ObservedObject var engine: GameEngine
    let onExit: () -> Void

    @State private var inspectedCard: CardDefinition? = nil
    @State private var inspectedPermanent: Permanent? = nil
    @State private var showLog: Bool = false
    @State private var showRules: Bool = false

    private var viewerIdx: Int { engine.viewingPlayerIndex }
    private var oppIdx: Int { engine.opponentIndexForView }
    private var viewer: PlayerState { engine.players[viewerIdx] }
    private var opponent: PlayerState { engine.players[oppIdx] }

    private var validTargets: Set<UUID> {
        if case .selectTarget(_, let card) = engine.pendingAction {
            return Set(engine.validTargetIDs(for: card, caster: engine.activePlayerIndex))
        }
        return []
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = CardMetrics.fitting(width: geo.size.width, height: geo.size.height)
            ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.11, green: 0.08, blue: 0.09),
                    Color(red: 0.07, green: 0.06, blue: 0.08),
                    Color(red: 0.12, green: 0.09, blue: 0.07),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 4) {
                // Top Opponent Bar
                playerStatusBar(player: opponent, isOpponent: true)

                // Opponent Battlefield
                battlefieldStrip(
                    permanents: opponent.battlefield,
                    isOpponentRow: true,
                    emptyText: "Opponent has no Catholics in play",
                    metrics: metrics
                )

                // Center Phase & Action Bar
                phaseActionBar

                // Player Battlefield
                battlefieldStrip(
                    permanents: viewer.battlefield,
                    isOpponentRow: false,
                    emptyText: "Tap a Sanctuary & Catholics in your hand to build your board",
                    metrics: metrics
                )

                // Player Status Bar
                playerStatusBar(player: viewer, isOpponent: false)

                // Player Hand
                let handOverflows = viewer.hand.count > metrics.visibleCardCount
                let handMetrics = handOverflows ? metrics.reservingHandCue() : metrics
                ZStack(alignment: .trailing) {
                    ScrollView(.horizontal, showsIndicators: handOverflows) {
                        HStack(alignment: .bottom, spacing: handMetrics.handSpacing) {
                            ForEach(viewer.hand) { inst in
                                let playable = engine.canPlay(inst, for: viewerIdx) && !engine.isAIThinking && engine.pendingAction == .none
                                HandCardView(
                                    card: inst.definition,
                                    isPlayable: playable,
                                    metrics: handMetrics,
                                    onTap: {
                                        if playable {
                                            engine.tapCardInHand(inst, by: viewerIdx)
                                        } else {
                                            inspectedCard = inst.definition
                                        }
                                    },
                                    onInspect: { inspectedCard = inst.definition }
                                )
                            }
                        }
                        .padding(.leading, handMetrics.handInset)
                        .padding(.trailing, handMetrics.handInset + (handOverflows ? 24 : 0))
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                    }
                    if handOverflows {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .black))
                            .foregroundColor(ManuscriptTheme.inkDark)
                            .frame(width: 22, height: 22)
                            .background(
                                Circle()
                                    .fill(ManuscriptTheme.goldGradient)
                                    .overlay(Circle().stroke(ManuscriptTheme.goldLight, lineWidth: 1))
                            )
                            .padding(.trailing, 4)
                            .accessibilityLabel("More cards, scroll sideways")
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: handMetrics.handStripHeight)
            }
            .padding(.top, 2)
            .padding(.bottom, 2)

            // Modal: Unverified Marian Apparition Choice
            if case .modalApparition(_, let card) = engine.pendingAction {
                apparitionModal(card: card)
            }

            // Modal: The Synodal Working Document Choice
            if case .modalSynod(_, let card) = engine.pendingAction {
                synodModal(card: card)
            }

            // Modal: Pass & Play Privacy Curtain
            if engine.showPassCurtain {
                passCurtainOverlay
            }

            // Modal: Victory / Defeat
            if let winner = engine.winnerIndex {
                victoryOverlay(winnerIndex: winner)
            }
            }
        }
        .sheet(item: $inspectedCard, onDismiss: { inspectedPermanent = nil }) { card in
            inspectSheet(card: card, permanent: inspectedPermanent) {
                inspectedCard = nil
                inspectedPermanent = nil
            }
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--shot-inspect") {
                inspectedCard = CardCatalog.card(byID: "trad_livestream_breakdown")
            }
            #endif
        }
        .sheet(isPresented: $showLog) {
            NavigationStack {
                List(engine.battleLog, id: \.self) { entry in
                    Text(entry)
                        .font(.system(size: 13, design: .serif))
                }
                .navigationTitle("Liturgical Log")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showLog = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showRules) {
            RulesScrollView(onBack: { showRules = false })
        }
    }

    private func playerStatusBar(player: PlayerState, isOpponent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if isOpponent {
                    Button(action: onExit) {
                        Image(systemName: "house.fill")
                            .font(.system(size: 14))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(7)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .accessibilityLabel("Home")
                }

                Text(player.name)
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isOpponent {
                    Button { showLog = true } label: {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 14))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(7)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .accessibilityLabel("Battle log")
                    Button { showRules = true } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 14))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(7)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    .accessibilityLabel("How to play")
                }
            }

            HStack(spacing: 8) {
                Text("Deck \(player.library.count) • Hand \(player.hand.count)")
                    .font(.system(size: 12, weight: .medium, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentDark)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                statPill(icon: "heart.fill", value: "\(player.morale)", color: .red)
                statPill(icon: "sparkles", value: "\(player.availableGrace)/\(player.totalGrace)", color: ManuscriptTheme.goldLight)
                statPill(icon: "flame.fill", value: "\(player.pride)/10", color: player.pride >= 7 ? .orange : .purple)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(player.faction.secondaryColor.opacity(0.85))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ManuscriptTheme.goldDark, lineWidth: 1)
                )
        )
        .padding(.horizontal, 8)
    }

    private func statPill(icon: String, value: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 13, weight: .heavy, design: .serif))
                .foregroundColor(ManuscriptTheme.parchmentLight)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.45))
                .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 0.8))
        )
    }

    private func battlefieldStrip(permanents: [Permanent], isOpponentRow: Bool, emptyText: String, metrics: CardMetrics) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ManuscriptTheme.goldDark.opacity(0.35), lineWidth: 1)
                )

            if permanents.isEmpty {
                Text(emptyText)
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundColor(ManuscriptTheme.parchmentDark.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            } else {
                let boardOverflows = permanents.count > metrics.visibleCardCount
                ScrollView(.horizontal, showsIndicators: boardOverflows) {
                    HStack(spacing: metrics.boardSpacing) {
                        ForEach(permanents) { perm in
                            let isAtk = engine.selectedAttackers.contains(perm.id)
                            let isBlk = engine.blockerAssignments.values.contains(perm.id)
                            let isSelBlk = engine.selectedBlockerID == perm.id
                            let isTarget = validTargets.contains(perm.id)

                            BoardPermanentView(
                                permanent: perm,
                                isAttacking: isAtk,
                                isBlocking: isBlk,
                                isSelectedBlocker: isSelBlk,
                                isValidTarget: isTarget,
                                combatPairNumber: engine.combatPairNumber(for: perm.id),
                                metrics: metrics,
                                onTap: { handlePermanentTap(perm, isOpponentRow: isOpponentRow) },
                                onInspect: {
                                    inspectedPermanent = perm
                                    inspectedCard = perm.card
                                }
                            )
                        }
                    }
                    .padding(.horizontal, max(4, metrics.boardInset - 8))
                    .padding(.vertical, 2)
                }
                .overlay(alignment: .trailing) {
                    if boardOverflows { RowOverflowCue() }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 8)
    }

    private func handlePermanentTap(_ perm: Permanent, isOpponentRow: Bool) {
        if case .selectTarget = engine.pendingAction {
            if validTargets.contains(perm.id) {
                engine.selectTargetPermanent(perm.id)
            }
            return
        }

        if engine.phase == .declareAttackers && !isOpponentRow && viewerIdx == engine.activePlayerIndex {
            engine.toggleAttacker(perm.id)
            return
        }

        if engine.phase == .declareBlockers && viewerIdx == engine.defendingPlayerIndex {
            if !isOpponentRow {
                engine.tapBlockerCandidate(perm.id)
            } else if engine.selectedAttackers.contains(perm.id) {
                engine.tapAttackerToBlock(perm.id)
            }
            return
        }

        inspectedPermanent = perm
        inspectedCard = perm.card
    }

    private var phaseActionBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("T\(engine.turnNumber) • \(engine.phase.rawValue)")
                    .font(.system(size: 13, weight: .heavy, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                Text(engine.statusBanner ?? "Tap cards to play; hold any card to inspect.")
                    .font(.system(size: 12.5, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            if case .selectTarget = engine.pendingAction {
                Button("Cancel") { engine.cancelPendingAction() }
                    .font(.system(size: 12, weight: .bold, design: .serif))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.red.opacity(0.8)))
            } else if !engine.isAIThinking && engine.winnerIndex == nil {
                HStack(spacing: 6) {
                    if engine.phase == .declareAttackers && engine.activePlayer.battlefield.filter({ $0.canAttack }).count >= 2 {
                        Button(action: { engine.toggleAllAttackers() }) {
                            Text("All")
                                .font(.system(size: 11.5, weight: .bold, design: .serif))
                                .foregroundColor(ManuscriptTheme.goldLight)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule()
                                        .fill(Color.white.opacity(0.08))
                                        .overlay(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                                )
                        }
                    }
                    Button(action: { engine.advancePhase() }) {
                        Text(primaryButtonTitle)
                            .font(.system(size: 14, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.inkDark)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(ManuscriptTheme.goldGradient))
                    }
                }
            } else if engine.isAIThinking {
                ProgressView()
                    .tint(ManuscriptTheme.goldLight)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ManuscriptTheme.velvetCard)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ManuscriptTheme.goldMid, lineWidth: 1.2)
                )
        )
        .padding(.horizontal, 8)
    }

    private var primaryButtonTitle: String {
        switch engine.phase {
        case .main1:
            let canAtk = engine.activePlayer.battlefield.contains { $0.canAttack }
            return canAtk ? "Combat →" : "End Turn"
        case .declareAttackers:
            return engine.selectedAttackers.isEmpty ? "Skip Combat" : "Attack (\(engine.selectedAttackers.count))"
        case .declareBlockers:
            return "Resolve Combat"
        case .main2:
            return "End Turn"
        }
    }

    private func apparitionModal(card: CardDefinition) -> some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(card.name)
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Choose one mystical outcome:")
                    .font(.system(size: 13, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)

                Button {
                    engine.resolveApparitionChoice(option: 0)
                } label: {
                    Text("Deal 3 Morale Damage & Gain 3 Pride")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(ManuscriptTheme.goldGradient))
                }

                Button {
                    engine.resolveApparitionChoice(option: 1)
                } label: {
                    Text("Opponent Discards 2 Random Cards")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Faction.traditionalist.primaryColor))
                }

                Button("Cancel") { engine.cancelPendingAction() }
                    .font(.system(size: 13, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentDark)
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(ManuscriptTheme.velvetCard)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(ManuscriptTheme.goldGradient, lineWidth: 2))
            )
            .padding(24)
        }
    }

    private func synodModal(card: CardDefinition) -> some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(card.name)
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                    .multilineTextAlignment(.center)
                Text("Choose one synodal synthesis:")
                    .font(.system(size: 13, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)

                Button {
                    engine.resolveSynodChoice(option: 0)
                } label: {
                    Text("Draw 2 Cards & Gain 3 Parish Morale")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(ManuscriptTheme.goldGradient))
                }

                Button {
                    engine.resolveSynodChoice(option: 1)
                } label: {
                    Text("Opponent Gains +3 Pride & Discards 1")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Faction.modernist.primaryColor))
                }

                Button("Cancel") { engine.cancelPendingAction() }
                    .font(.system(size: 13, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentDark)
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(ManuscriptTheme.velvetCard)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(ManuscriptTheme.goldGradient, lineWidth: 2))
            )
            .padding(24)
        }
    }

    private var passCurtainOverlay: some View {
        ZStack {
            ManuscriptTheme.velvetBg.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 38))
                    .foregroundColor(ManuscriptTheme.goldLight)
                Text("Pass the iPhone to")
                    .font(.system(size: 15, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentDark)
                Text(engine.players[viewerIdx].name)
                    .font(.system(size: 24, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                Button("I’m Ready") {
                    engine.showPassCurtain = false
                }
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundColor(ManuscriptTheme.inkDark)
                .padding(.horizontal, 36)
                .padding(.vertical, 12)
                .background(Capsule().fill(ManuscriptTheme.goldGradient))
            }
        }
    }

    private func victoryOverlay(winnerIndex: Int) -> some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(ManuscriptTheme.goldGradient)
                Text("LITURGY WAR DECIDED!")
                    .font(.system(size: 22, weight: .black, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                Text("\(engine.players[winnerIndex].name) wins the parish!")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)
                    .multilineTextAlignment(.center)
                Text(engine.victoryHeadline(for: winnerIndex))
                    .font(.system(size: 12.5, design: .serif))
                    .italic()
                    .foregroundColor(ManuscriptTheme.parchmentDark)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
                HStack(spacing: 12) {
                    Button("Rematch") {
                        engine.rematch()
                    }
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(ManuscriptTheme.goldGradient))

                    Button("Home") { onExit() }
                        .font(.system(size: 15, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1.5))
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(ManuscriptTheme.velvetCard)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(ManuscriptTheme.goldGradient, lineWidth: 2.5))
            )
            .padding(24)
        }
    }
}

private func inspectSheet(card: CardDefinition, permanent: Permanent?, onClose: @escaping () -> Void) -> some View {
    ZStack {
        ManuscriptTheme.velvetBg.ignoresSafeArea()
        ScrollView {
            VStack(spacing: 14) {
                if let perm = permanent {
                    VStack(spacing: 4) {
                        Text("In Play: \(perm.effectiveAtk)/\(perm.remainingDef)\(perm.allKeywords.isEmpty ? "" : " • " + perm.allKeywords.map(\.rawValue).sorted().joined(separator: ", "))")
                            .font(.system(size: 14, weight: .bold, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .multilineTextAlignment(.center)
                        if !perm.attachedDevotions.isEmpty {
                            Text("Equipped: \(perm.attachedDevotions.map(\.name).joined(separator: ", "))")
                                .font(.system(size: 13, design: .serif))
                                .foregroundColor(ManuscriptTheme.parchmentLight)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(ManuscriptTheme.velvetCard)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(ManuscriptTheme.goldDark, lineWidth: 1))
                    )
                    .padding(.horizontal, 16)
                }

                FullManuscriptCardView(card: card)
                    .padding(.horizontal, 16)

                Button("Close", action: onClose)
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(ManuscriptTheme.goldGradient))
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Card Compendium & Deck Builder
struct CompendiumView: View {
    @EnvironmentObject var deckStore: DeckStore
    let onBack: () -> Void

    @State private var selectedFaction: Faction? = nil
    @State private var searchText: String = ""
    @State private var deckBuilderMode: Bool = false
    @State private var inspectedCard: CardDefinition? = nil

    private var filteredCards: [CardDefinition] {
        CardCatalog.allCards.filter { card in
            if let f = selectedFaction, card.faction != f { return false }
            if !searchText.isEmpty {
                let q = searchText.lowercased()
                return card.name.lowercased().contains(q)
                    || card.rulesText.lowercased().contains(q)
                    || card.flavorText.lowercased().contains(q)
                    || card.kind.rawValue.lowercased().contains(q)
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(action: onBack) {
                    Label("Home", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.goldLight)
                }
                Spacer()
                Text(deckBuilderMode ? "Deck Builder (\(deckStore.customDeckIDs.count)/40)" : "Card Compendium (\(filteredCards.count))")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.parchmentLight)
                Spacer()
                Button(deckBuilderMode ? "Browse" : "Deck") {
                    deckBuilderMode.toggle()
                }
                .font(.system(size: 12.5, weight: .bold, design: .serif))
                .foregroundColor(ManuscriptTheme.inkDark)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(ManuscriptTheme.goldGradient))
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            // Search & Faction filter
            HStack(spacing: 6) {
                filterChip("All", faction: nil)
                filterChip("RadTrad", faction: .traditionalist)
                filterChip("Modernist", faction: .modernist)
                filterChip("Neutral", faction: .neutral)
            }
            .padding(.horizontal, 12)

            TextField("Search \(CardCatalog.allCards.count) cards...", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .serif))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color.white.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(ManuscriptTheme.goldDark, lineWidth: 1))
                )
                .padding(.horizontal, 12)

            if deckBuilderMode {
                let deckCards = deckStore.customDeckCards
                let sanctCount = deckCards.filter { $0.kind == .sanctuary }.count
                let cathCount = deckCards.filter { $0.kind == .catholic }.count
                let spellCount = deckCards.count - sanctCount - cathCount
                VStack(spacing: 6) {
                    Text("Sanctuaries: \(sanctCount) • Catholics: \(cathCount) • Spells/Devotions: \(spellCount)")
                        .font(.system(size: 11, weight: .semibold, design: .serif))
                        .foregroundColor(sanctCount < 10 || deckCards.count != 40 ? .orange : ManuscriptTheme.goldLight)
                    HStack(spacing: 8) {
                        Button("Load RadTrad 40") { deckStore.loadPreset(.traditionalist) }
                            .font(.system(size: 11.5, weight: .bold, design: .serif))
                            .foregroundColor(ManuscriptTheme.parchmentLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Faction.traditionalist.primaryColor))
                        Button("Load Modernist 40") { deckStore.loadPreset(.modernist) }
                            .font(.system(size: 11.5, weight: .bold, design: .serif))
                            .foregroundColor(ManuscriptTheme.parchmentLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Faction.modernist.primaryColor))
                    }
                }
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270, maximum: 310), spacing: 16)], spacing: 16) {
                    ForEach(filteredCards) { card in
                        VStack(spacing: 4) {
                            FullManuscriptCardView(card: card)
                                .frame(maxWidth: 300)
                                .onTapGesture { inspectedCard = card }

                            if deckBuilderMode {
                                HStack(spacing: 10) {
                                    Button { deckStore.remove(card) } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundColor(.red)
                                    }
                                    Text("\(deckStore.count(of: card.id))")
                                        .font(.system(size: 13, weight: .bold, design: .serif))
                                        .foregroundColor(ManuscriptTheme.goldLight)
                                    Button { deckStore.add(card) } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundColor(.green)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 20)
            }
        }
        .sheet(item: $inspectedCard) { card in
            inspectSheet(card: card, permanent: nil) {
                inspectedCard = nil
            }
        }
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--shot-compendium-sedevacantist") {
                searchText = "Sedevacantist"
            } else if args.contains("--shot-compendium-gatekeeper") {
                searchText = "Gatekeeper"
            } else if args.contains("--shot-compendium-coffee") {
                searchText = "Donuts"
            } else if args.contains("--shot-compendium-synod") {
                searchText = "Synodality Facilitator"
            } else if args.contains("--shot-compendium-inclusive") {
                searchText = "Inclusive-Language"
            } else if args.contains("--shot-compendium-pastoral") {
                searchText = "Pastoral Accompaniment"
            } else if args.contains("--shot-compendium-beige") {
                searchText = "Beige-Carpet"
            } else if args.contains("--shot-compendium-gym") {
                searchText = "Parish-Gym"
            }
            #endif
        }
    }

    private func filterChip(_ label: String, faction: Faction?) -> some View {
        let active = selectedFaction == faction
        return Button {
            selectedFaction = faction
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .bold, design: .serif))
                .foregroundColor(active ? ManuscriptTheme.inkDark : ManuscriptTheme.parchmentLight)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(active ? ManuscriptTheme.goldGradient : LinearGradient(colors: [Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                )
        }
    }
}

// MARK: - Rules Scroll
struct RulesScrollView: View {
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.goldLight)
                }
                Spacer()
                Text("How to Play")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ruleSection(
                        title: "1. Objective",
                        body: "Both players begin with 20 Parish Morale and a 40-card deck. Summon Catholics, equip Devotions, and launch satirical Arguments to reduce your opponent’s Parish Morale to 0."
                    )
                    ruleSection(
                        title: "2. Sanctuaries & Grace",
                        body: "Once per turn during your Main Phase, play 1 Sanctuary card from your hand. Each untapped Sanctuary provides 1 Grace to pay for cards. All your Sanctuaries and Catholics untap automatically at the start of your turn."
                    )
                    ruleSection(
                        title: "3. Turn Phases",
                        body: "• Untap & Draw: Automatic at turn start (first player skips Draw on Turn 1).\n• Main Phase: Play 1 Sanctuary, summon Catholics, equip Devotions, and cast Arguments, Decrees, or Scandals.\n• Combat Phase: Tap ready Catholics to declare Attackers. The defender assigns untapped Catholics as Blockers. Unblocked Attackers damage opposing Morale!\n• Second Main & End: Cast any remaining cards, then pass the turn. Surviving Catholics heal to full Defense at end of turn."
                    )
                    ruleSection(
                        title: "4. The Pride Meter (0–10)",
                        body: "Many spicy cards grant Pride—and some internet-bait cards even pile Pride onto your opponent! If either player’s Pride reaches 10, they suffer a Humility Check: lose 3 Parish Morale, discard 1 random card, and reset Pride to 0. Cards like Silent Adoration and The Confessional Line lower Pride."
                    )
                    ruleSection(
                        title: "5. Keywords",
                        body: "• Zeal: Can attack the turn it enters play.\n• Steadfast: Does not tap when attacking.\n• Scrupulous: Deals combat damage first.\n• Charismatic: Damage dealt restores your Parish Morale.\n• Defender: Cannot attack, but excels at blocking."
                    )
                }
                .padding(16)
            }
        }
        .background(ManuscriptTheme.velvetBg.ignoresSafeArea())
    }

    private func ruleSection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .serif))
                .foregroundColor(ManuscriptTheme.goldLight)
            Text(body)
                .font(.system(size: 13.5, design: .serif))
                .foregroundColor(ManuscriptTheme.parchmentLight)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ManuscriptTheme.velvetCard)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(ManuscriptTheme.goldDark, lineWidth: 1.2)
                )
        )
    }
}
