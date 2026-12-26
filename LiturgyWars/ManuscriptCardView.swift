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

/// Full illuminated-manuscript collector card (used in Compendium & Tap-to-Inspect modal)
struct FullManuscriptCardView: View {
    let card: CardDefinition

    var body: some View {
        ZStack {
            // Outer velvet & gold border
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

            VStack(spacing: 6) {
                // Title Scroll Header
                HStack(spacing: 6) {
                    Image(systemName: card.faction.emblem)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(ManuscriptTheme.goldLight)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(card.faction.primaryColor)
                                .overlay(Circle().stroke(ManuscriptTheme.goldMid, lineWidth: 1.5))
                        )

                    Text(card.name)
                        .font(.system(size: 15, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .center)

                    if card.kind != .sanctuary {
                        VStack(spacing: -2) {
                            Text("\(card.cost)")
                                .font(.system(size: 14, weight: .heavy, design: .serif))
                                .foregroundColor(ManuscriptTheme.goldLight)
                            Text("GRACE")
                                .font(.system(size: 6, weight: .bold, design: .serif))
                                .foregroundColor(ManuscriptTheme.goldLight.opacity(0.9))
                        }
                        .frame(width: 30, height: 30)
                        .background(
                            Circle()
                                .fill(card.faction.secondaryColor)
                                .overlay(Circle().stroke(ManuscriptTheme.goldGradient, lineWidth: 1.8))
                        )
                    } else {
                        Text("+1G")
                            .font(.system(size: 10, weight: .bold, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(card.faction.secondaryColor)
                                    .overlay(Circle().stroke(ManuscriptTheme.goldGradient, lineWidth: 1.8))
                            )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(ManuscriptTheme.parchmentGradient)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(ManuscriptTheme.goldDark, lineWidth: 1.5)
                        )
                )

                // Art Window
                Image(card.artName)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 162)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(ManuscriptTheme.goldGradient, lineWidth: 2.5)
                    )

                // Crimson / Sapphire Type Ribbon + ATK/DEF Plaque
                HStack(spacing: 6) {
                    Text("✦")
                        .font(.system(size: 10))
                        .foregroundColor(ManuscriptTheme.goldLight)

                    Text(card.typeLine)
                        .font(.system(size: 11.5, weight: .bold, design: .serif))
                        .italic()
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Spacer(minLength: 4)

                    if card.kind == .catholic {
                        Text("\(card.attack) ATK / \(card.defense) DEF")
                            .font(.system(size: 11, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.45))
                                    .overlay(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                            )
                    } else {
                        Text("✦")
                            .font(.system(size: 10))
                            .foregroundColor(ManuscriptTheme.goldLight)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(card.faction.primaryColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(ManuscriptTheme.goldMid, lineWidth: 1.5)
                        )
                )

                // Parchment Rules & Flavor Box
                VStack(spacing: 6) {
                    if !card.abilityTitle.isEmpty {
                        Text(card.abilityTitle)
                            .font(.system(size: 11.5, weight: .bold, design: .serif))
                            .italic()
                            .foregroundColor(ManuscriptTheme.parchmentLight)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(card.faction.primaryColor)
                                    .overlay(Capsule().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                            )
                    }

                    if !card.keywords.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(card.keywords, id: \.self) { kw in
                                Text(kw.rawValue.uppercased())
                                    .font(.system(size: 8.5, weight: .heavy, design: .serif))
                                    .foregroundColor(card.faction.primaryColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(ManuscriptTheme.goldLight.opacity(0.45))
                                            .overlay(Capsule().stroke(ManuscriptTheme.goldDark, lineWidth: 0.8))
                                    )
                            }
                        }
                    }

                    Text(card.rulesText)
                        .font(.system(size: 12, weight: .medium, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)

                    // Ornate cross divider
                    HStack(spacing: 6) {
                        Rectangle().fill(ManuscriptTheme.goldDark.opacity(0.5)).frame(height: 1)
                        Text("✚").font(.system(size: 9)).foregroundColor(ManuscriptTheme.goldDark)
                        Rectangle().fill(ManuscriptTheme.goldDark.opacity(0.5)).frame(height: 1)
                    }
                    .padding(.horizontal, 18)

                    Text(card.flavorText)
                        .font(.system(size: 10.5, weight: .regular, design: .serif))
                        .italic()
                        .foregroundColor(ManuscriptTheme.inkDark.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(ManuscriptTheme.parchmentGradient)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(ManuscriptTheme.goldDark, lineWidth: 1.5)
                        )
                )
            }
            .padding(10)
        }
        .aspectRatio(0.68, contentMode: .fit)
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

/// Compact playable card in Hand
struct HandCardView: View {
    let card: CardDefinition
    let isPlayable: Bool
    let onTap: () -> Void
    let onInspect: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    Text(card.name)
                        .font(.system(size: 9.5, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.inkDark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer(minLength: 2)
                    Text(card.kind == .sanctuary ? "G" : "\(card.cost)")
                        .font(.system(size: 10, weight: .heavy, design: .serif))
                        .foregroundColor(ManuscriptTheme.goldLight)
                        .frame(width: 18, height: 18)
                        .background(
                            Circle()
                                .fill(card.faction.primaryColor)
                                .overlay(Circle().stroke(ManuscriptTheme.goldMid, lineWidth: 1))
                        )
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(ManuscriptTheme.parchmentLight)
                )

                Image(card.artName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 88, height: 54)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(ManuscriptTheme.goldMid, lineWidth: 1))

                HStack(spacing: 2) {
                    Text(card.kind.rawValue)
                        .font(.system(size: 7.5, weight: .bold, design: .serif))
                        .foregroundColor(ManuscriptTheme.parchmentLight)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if card.kind == .catholic {
                        Text("\(card.attack)/\(card.defense)")
                            .font(.system(size: 9, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                    } else if card.kind == .devotion {
                        Text("+\(card.devotionAtk)/+\(card.devotionDef)")
                            .font(.system(size: 8.5, weight: .heavy, design: .serif))
                            .foregroundColor(ManuscriptTheme.goldLight)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(card.faction.primaryColor)
                )

                Text(card.rulesText)
                    .font(.system(size: 7.2, weight: .medium, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(ManuscriptTheme.parchmentMid.opacity(0.95))
                    )
            }
            .padding(5)
            .frame(width: 100, height: 136)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(card.faction.secondaryColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isPlayable ? ManuscriptTheme.goldLight : ManuscriptTheme.goldDark.opacity(0.5),
                                lineWidth: isPlayable ? 2.4 : 1.2
                            )
                    )
            )
            .shadow(color: isPlayable ? ManuscriptTheme.goldLight.opacity(0.45) : .black.opacity(0.3), radius: isPlayable ? 5 : 2, y: 2)
            .opacity(isPlayable ? 1.0 : 0.72)
            .onTapGesture(perform: onTap)
            .onLongPressGesture(perform: onInspect)

            // Small inspect button
            Button(action: onInspect) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(ManuscriptTheme.goldLight, Color.black.opacity(0.75))
            }
            .offset(x: 4, y: -5)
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
            VStack(spacing: 2) {
                Text(permanent.card.name)
                    .font(.system(size: 8.5, weight: .bold, design: .serif))
                    .foregroundColor(ManuscriptTheme.inkDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1.5)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 4).fill(ManuscriptTheme.parchmentLight))

                ZStack(alignment: .bottomLeading) {
                    Image(permanent.card.artName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 78, height: 50)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    if permanent.summoningSick && !permanent.allKeywords.contains(.zeal) {
                        Text("Zzz")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                            .padding(2)
                    } else if !permanent.allKeywords.isEmpty {
                        Text(permanent.allKeywords.map { String($0.rawValue.prefix(3)) }.sorted().joined(separator: "·"))
                            .font(.system(size: 7, weight: .heavy))
                            .foregroundColor(ManuscriptTheme.goldLight)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.black.opacity(0.75)))
                            .padding(2)
                    }
                }

                HStack {
                    if !permanent.attachedDevotions.isEmpty {
                        Label("\(permanent.attachedDevotions.count)", systemImage: "shield.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(ManuscriptTheme.goldLight)
                    }
                    Spacer(minLength: 2)
                    Text("\(permanent.effectiveAtk) / \(permanent.remainingDef)")
                        .font(.system(size: 10.5, weight: .heavy, design: .serif))
                        .foregroundColor(permanent.damageTaken > 0 ? Color.orange : ManuscriptTheme.goldLight)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(permanent.card.faction.primaryColor))
            }
            .padding(4)
            .frame(width: 88, height: 96)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(permanent.card.faction.secondaryColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: (isAttacking || isBlocking || isSelectedBlocker || isValidTarget) ? 2.6 : 1.4)
                    )
            )
            .rotationEffect(.degrees(permanent.isTapped ? 10 : 0))
            .opacity(permanent.isTapped ? 0.72 : 1.0)
            .shadow(color: borderColor.opacity(0.45), radius: (isAttacking || isValidTarget) ? 6 : 2)
            .onTapGesture(perform: onTap)
            .onLongPressGesture(perform: onInspect)

            if isAttacking {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10))
                    if let pair = combatPairNumber {
                        Text("\(pair)")
                            .font(.system(size: 9, weight: .black, design: .serif))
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
                        .font(.system(size: 10))
                    if let pair = combatPairNumber {
                        Text("\(pair)")
                            .font(.system(size: 9, weight: .black, design: .serif))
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
