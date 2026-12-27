import SwiftUI

enum ManuscriptTheme {
    static let goldLight = Color(red: 0.96, green: 0.85, blue: 0.54)
    static let goldMid = Color(red: 0.82, green: 0.64, blue: 0.25)
    static let goldDark = Color(red: 0.54, green: 0.38, blue: 0.12)
    static let parchmentLight = Color(red: 0.96, green: 0.91, blue: 0.79)
    static let parchmentMid = Color(red: 0.90, green: 0.82, blue: 0.65)
    static let parchmentDark = Color(red: 0.79, green: 0.68, blue: 0.49)
    static let inkDark = Color(red: 0.16, green: 0.10, blue: 0.06)
    static let velvetBg = Color(red: 0.09, green: 0.07, blue: 0.08)
    static let velvetCard = Color(red: 0.15, green: 0.11, blue: 0.12)

    static let goldGradient = LinearGradient(
        colors: [goldLight, goldMid, goldDark, goldMid, goldLight],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let parchmentGradient = LinearGradient(
        colors: [parchmentLight, parchmentMid, parchmentLight],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// Screen-aware card sizes. iPhone 12 mini is 375pt wide; Pro Max phones are ~430pt.
struct CardMetrics: Equatable {
    let handWidth: CGFloat
    let handHeight: CGFloat
    let boardWidth: CGFloat
    let boardHeight: CGFloat
    let handStripHeight: CGFloat
    let titleSize: CGFloat
    let rulesSize: CGFloat
    let boardTitleSize: CGFloat
    let handSpacing: CGFloat
    let boardSpacing: CGFloat
    let handInset: CGFloat
    let boardInset: CGFloat
    let visibleCardCount: Int

    static func fitting(width: CGFloat, height: CGFloat) -> CardMetrics {
        let compact = width < 390
        let short = height < 740
        let visible = 3
        let handSpacing: CGFloat = compact ? 6 : 8
        let boardSpacing: CGFloat = compact ? 6 : 8
        let handInset: CGFloat = compact ? 8 : 12
        let boardInset: CGFloat = compact ? 14 : 18
        // Size three cards to the screen so an iPhone 12 mini can show a full row.
        let handWidth = floor((width - handInset * 2 - handSpacing * CGFloat(visible - 1)) / CGFloat(visible))
        let boardWidth = floor((width - boardInset * 2 - boardSpacing * CGFloat(visible - 1)) / CGFloat(visible))
        let resolvedHandWidth = max(108, handWidth)
        // Hand paintings are 4:3 and as wide as the card interior, so the strip grows with the art.
        let handArtHeight = ceil((resolvedHandWidth - 10) * 3.0 / 4.0)
        // Room for a wrapped title, a one-line type row, the longest 11 pt rules,
        // and padding under the last line so descenders stay inside the rules box.
        let handTextBudget: CGFloat = short ? 198 : (compact ? 214 : 222)
        let handHeight = handArtHeight + handTextBudget
        // Board rows stay compact so a full 4:3 hand painting still fits above the home indicator.
        let boardHeight: CGFloat = short ? 136 : (compact ? 142 : 152)
        return CardMetrics(
            handWidth: resolvedHandWidth,
            handHeight: handHeight,
            boardWidth: max(104, boardWidth),
            boardHeight: boardHeight,
            handStripHeight: handHeight + 12,
            titleSize: compact ? 11 : 12.5,
            rulesSize: 11,
            boardTitleSize: compact ? 10.5 : 11.5,
            handSpacing: handSpacing,
            boardSpacing: boardSpacing,
            handInset: handInset,
            boardInset: boardInset,
            visibleCardCount: visible
        )
    }

    static let fallback = CardMetrics.fitting(width: 375, height: 812)

    /// Narrow the hand just enough for a trailing scroll cue, while keeping three cards on screen.
    func reservingHandCue() -> CardMetrics {
        let gutter: CGFloat = 24
        let newWidth = max(100, handWidth - ceil(gutter / 3))
        let oldArt = ceil((handWidth - 10) * 3.0 / 4.0)
        let newArt = ceil((newWidth - 10) * 3.0 / 4.0)
        let newHeight = handHeight - oldArt + newArt
        return CardMetrics(
            handWidth: newWidth,
            handHeight: newHeight,
            boardWidth: boardWidth,
            boardHeight: boardHeight,
            handStripHeight: newHeight + 12,
            titleSize: titleSize,
            rulesSize: rulesSize,
            boardTitleSize: boardTitleSize,
            handSpacing: handSpacing,
            boardSpacing: boardSpacing,
            handInset: handInset,
            boardInset: boardInset,
            visibleCardCount: visibleCardCount
        )
    }
}

/// Shows the whole 4:3 painting. Letterboxes with the card background instead of cropping.
struct CardArtView: View {
    let artName: String
    var cornerRadius: CGFloat = 8
    var background: Color = ManuscriptTheme.velvetCard
    var border: Color = ManuscriptTheme.goldMid
    var borderWidth: CGFloat = 1

    var body: some View {
        ZStack {
            background
            Image(artName)
                .resizable()
                .scaledToFit()
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(border, lineWidth: borderWidth)
        )
    }
}

/// Trailing fade and chevron so an overflowing card row reads as scrollable.
struct RowOverflowCue: View {
    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .black))
                .foregroundColor(ManuscriptTheme.inkDark)
                .frame(width: 22, height: 22)
                .background(
                    Circle()
                        .fill(ManuscriptTheme.goldGradient)
                        .overlay(Circle().stroke(ManuscriptTheme.goldLight, lineWidth: 1))
                )
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                .padding(.trailing, 3)
        }
        .allowsHitTesting(false)
        .accessibilityLabel("More cards, scroll sideways")
    }
}

/// Full illuminated-manuscript collector card (used in Compendium & Tap-to-Inspect modal)
struct FullManuscriptCardView: View {
    let card: CardDefinition

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [card.faction.primaryColor, card.faction.secondaryColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(ManuscriptTheme.goldGradient, lineWidth: 4.5)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(ManuscriptTheme.goldDark.opacity(0.8), lineWidth: 1)
                        .padding(6)
                )

            VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: card.faction.emblem)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(ManuscriptTheme.goldLight)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(card.faction.primaryColor)
                                .overlay(Circle().stroke(ManuscriptTheme.goldMid, lineWidth: 1.5))
                        )

                    Text(card.name)
                        .font(.system(size: 17, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .accessibilityAddTraits(.isHeader)

                    if card.kind != .sanctuary {
                        VStack(spacing: -1) {
                            Text("\(card.cost)")
                                .font(.system(size: 16, weight: .heavy, design: .serif))
                                .foregroundColor(ManuscriptTheme.goldLight)
                            Text("GRACE")
                                .font(.system(size: 7, weight: .bold, design: .serif))
                                .foregroundColor(ManuscriptTheme.goldLight.opacity(0.9))
                        }
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(card.faction.secondaryColor)
                                .overlay(Circle().stroke(ManuscriptTheme.goldGradient, lineWidth: 1.8))
                        )
                    } else {
                        Text("+1G")
                            .font(.system(size: 11, weight: .bold, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(card.faction.secondaryColor)
                                    .overlay(Circle().stroke(ManuscriptTheme.goldGradient, lineWidth: 1.8))
                            )
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(ManuscriptTheme.parchmentGradient)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(ManuscriptTheme.goldDark, lineWidth: 1.5)
                        )
                )

                CardArtView(
                    artName: card.artName,
                    cornerRadius: 8,
                    background: card.faction.secondaryColor,
                    border: ManuscriptTheme.goldMid,
                    borderWidth: 2.5
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)

                HStack(alignment: .center, spacing: 6) {
                    Text("✦")
                        .font(.system(size: 11))
                        .foregroundColor(ManuscriptTheme.goldLight)

                    Text(card.typeLine)
                        .font(.system(size: 13, weight: .bold, design: .serif))
                        .italic()
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    if card.kind == .catholic {
                        Text("\(card.attack) ATK / \(card.defense) DEF")
                            .font(.system(size: 12, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.45))
                                    .overlay(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                            )
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(card.faction.primaryColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(ManuscriptTheme.goldMid, lineWidth: 1.5)
                        )
                )

                VStack(spacing: 8) {
                    if !card.abilityTitle.isEmpty {
                        Text(card.abilityTitle)
                            .font(.system(size: 13, weight: .bold, design: .serif))
                            .italic()
                            .foregroundColor(ManuscriptTheme.parchmentLight)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(card.faction.primaryColor)
                                    .overlay(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                            )
                    }

                    if !card.keywords.isEmpty {
                        FlexibleKeywordRow(keywords: card.keywords, tint: card.faction.primaryColor)
                    }

                    Text(card.rulesText)
                        .font(.system(size: 15, weight: .medium, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)

                    HStack(spacing: 6) {
                        Rectangle().fill(ManuscriptTheme.goldDark.opacity(0.5)).frame(height: 1)
                        Text("✚").font(.system(size: 10)).foregroundColor(ManuscriptTheme.goldDark)
                        Rectangle().fill(ManuscriptTheme.goldDark.opacity(0.5)).frame(height: 1)
                    }
                    .padding(.horizontal, 18)

                    Text(card.flavorText)
                        .font(.system(size: 13, weight: .regular, design: .serif))
                        .italic()
                        .foregroundColor(ManuscriptTheme.inkDark.opacity(0.88))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(ManuscriptTheme.parchmentGradient)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(ManuscriptTheme.goldDark, lineWidth: 1.5)
                        )
                )
            }
            .padding(12)
        }
        .frame(maxWidth: 360)
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(card.name). \(card.typeLine). \(card.rulesText)")
    }
}

private struct FlexibleKeywordRow: View {
    let keywords: [Keyword]
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(keywords, id: \.self) { kw in
                Text(kw.rawValue.uppercased())
                    .font(.system(size: 10, weight: .heavy, design: .serif))
                    .foregroundColor(tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(ManuscriptTheme.goldLight.opacity(0.45))
                            .overlay(Capsule().stroke(ManuscriptTheme.goldDark, lineWidth: 0.8))
                    )
            }
        }
    }
}

/// Compact playable card in Hand
struct HandCardView: View {
    let card: CardDefinition
    let isPlayable: Bool
    var metrics: CardMetrics = .fallback
    let onTap: () -> Void
    let onInspect: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 3) {
                Text(card.name)
                    .font(.system(size: metrics.titleSize, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(ManuscriptTheme.parchmentLight)
                    )

                CardArtView(
                    artName: card.artName,
                    cornerRadius: 5,
                    background: card.faction.secondaryColor
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)

                HStack(spacing: 3) {
                    Text(card.kind.rawValue)
                        .font(.system(size: 10, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    Spacer(minLength: 2)
                    if card.kind == .catholic {
                        Text("\(card.attack)/\(card.defense)")
                            .font(.system(size: 12, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    } else if card.kind == .devotion {
                        Text("+\(card.devotionAtk)/+\(card.devotionDef)")
                            .font(.system(size: 11, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(card.faction.primaryColor)
                )

                Text(card.rulesText)
                    .font(.system(size: metrics.rulesSize, weight: .medium, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .top)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(ManuscriptTheme.parchmentMid.opacity(0.95))
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            .padding(5)
            .padding(.top, 5)
            .frame(width: metrics.handWidth, height: metrics.handHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(card.faction.secondaryColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isPlayable ? ManuscriptTheme.goldLight : ManuscriptTheme.goldDark.opacity(0.5),
                                lineWidth: isPlayable ? 2.4 : 1.2
                            )
                    )
            )
            .shadow(color: isPlayable ? ManuscriptTheme.goldLight.opacity(0.45) : .black.opacity(0.3), radius: isPlayable ? 5 : 2, y: 2)
            .opacity(isPlayable ? 1.0 : 0.78)
            .onTapGesture(perform: onTap)
            .onLongPressGesture(perform: onInspect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(card.name). \(card.rulesText)")
            .accessibilityHint("Tap to play if able. Hold to inspect the full card.")

            HStack {
                Button(action: onInspect) {
                    Image(systemName: "magnifyingglass.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(ManuscriptTheme.goldLight, Color.black.opacity(0.75))
                }
                .accessibilityLabel("Inspect \(card.name)")

                Spacer()

                Text(card.kind == .sanctuary ? "G" : "\(card.cost)")
                    .font(.system(size: 13, weight: .heavy, design: .serif))
                    .foregroundColor(ManuscriptTheme.goldLight)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(card.faction.primaryColor)
                            .overlay(Circle().stroke(ManuscriptTheme.goldMid, lineWidth: 1.2))
                    )
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 2)
            .offset(y: -2)
        }
    }
}

/// Compact Permanent tile on the Battlefield
struct BoardPermanentView: View {
    let permanent: Permanent
    let isAttacking: Bool
    let isBlocking: Bool
    let isSelectedBlocker: Bool
    let isValidTarget: Bool
    var combatPairNumber: Int? = nil
    var metrics: CardMetrics = .fallback
    let onTap: () -> Void
    let onInspect: () -> Void

    private var borderColor: Color {
        if isValidTarget { return Color.yellow }
        if isAttacking { return Color.red }
        if isSelectedBlocker || isBlocking { return Color.cyan }
        return permanent.canAttack ? ManuscriptTheme.goldLight : ManuscriptTheme.goldDark.opacity(0.7)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 3) {
                Text(permanent.card.name)
                    .font(.system(size: metrics.boardTitleSize, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 5).fill(ManuscriptTheme.parchmentLight))

                CardArtView(
                    artName: permanent.card.artName,
                    cornerRadius: 5,
                    background: permanent.card.faction.secondaryColor
                )
                .frame(width: metrics.boardWidth - 12)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)

                HStack(spacing: 3) {
                    if permanent.summoningSick && !permanent.allKeywords.contains(.zeal) {
                        Text("Zzz")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                    } else if !permanent.allKeywords.isEmpty {
                        Text(permanent.allKeywords.map(\.rawValue).sorted().joined(separator: " · "))
                            .font(.system(size: 8, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if !permanent.attachedDevotions.isEmpty {
                        Label("\(permanent.attachedDevotions.count)", systemImage: "shield.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(ManuscriptTheme.goldLight)
                    }
                    Spacer(minLength: 2)
                    Text("\(permanent.effectiveAtk) / \(permanent.remainingDef)")
                        .font(.system(size: 12, weight: .heavy, design: .serif))
                        .foregroundColor(permanent.damageTaken > 0 ? Color.orange : ManuscriptTheme.goldLight)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(permanent.card.faction.primaryColor))
            }
            .padding(4)
            .frame(width: metrics.boardWidth)
            .frame(minHeight: metrics.boardHeight)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(permanent.card.faction.secondaryColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: (isAttacking || isBlocking || isSelectedBlocker || isValidTarget) ? 2.6 : 1.4)
                    )
            )
            .rotationEffect(.degrees(permanent.isTapped ? 10 : 0))
            .opacity(permanent.isTapped ? 0.72 : 1.0)
            .shadow(color: borderColor.opacity(0.45), radius: (isAttacking || isValidTarget) ? 6 : 2)
            .onTapGesture(perform: onTap)
            .onLongPressGesture(perform: onInspect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(permanent.card.name), \(permanent.effectiveAtk) attack, \(permanent.remainingDef) defense")
            .accessibilityHint("Tap to select. Hold to inspect.")

            if isAttacking {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 11))
                    if let pair = combatPairNumber {
                        Text("\(pair)")
                            .font(.system(size: 10, weight: .black, design: .serif))
                    }
                }
                .foregroundColor(.red)
                .padding(.horizontal, combatPairNumber != nil ? 5 : 3)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .offset(x: 4, y: -4)
            } else if isBlocking || isSelectedBlocker {
                HStack(spacing: 2) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 11))
                    if let pair = combatPairNumber {
                        Text("\(pair)")
                            .font(.system(size: 10, weight: .black, design: .serif))
                    }
                }
                .foregroundColor(.cyan)
                .padding(.horizontal, combatPairNumber != nil ? 5 : 3)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .offset(x: 4, y: -4)
            }
        }
    }
}
