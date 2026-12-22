import SwiftUI

// MARK: - Ambient Obsidian Background

struct VPBackground: View {
    var accentGlow: Color = VPTheme.goldPrimary

    var body: some View {
        ZStack {
            VPTheme.bgCanvas
                .ignoresSafeArea()

            // Subtle upper-right champagne ambient glow
            RadialGradient(
                colors: [
                    accentGlow.opacity(0.11),
                    accentGlow.opacity(0.03),
                    Color.clear
                ],
                center: .init(x: 0.85, y: 0.08),
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()

            // Subtle lower-left depth vignette
            RadialGradient(
                colors: [
                    VPTheme.accentGood.opacity(0.07),
                    Color.clear
                ],
                center: .init(x: 0.12, y: 0.92),
                startRadius: 10,
                endRadius: 320
            )
            .ignoresSafeArea()
        }
    }
}

// MARK: - Luxury Surface Card

struct VPLuxuryCard<Content: View>: View {
    var cornerRadius: CGFloat = VPTheme.cardRadius
    var padding: CGFloat = 18
    var highlightBorder: Bool = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(VPTheme.cardSurfaceGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlightBorder ? VPTheme.goldGradient : VPTheme.goldBorderGradient,
                        lineWidth: highlightBorder ? 1.1 : 0.75
                    )
            )
            .shadow(color: VPTheme.cardShadow, radius: 18, x: 0, y: 10)
    }
}

// MARK: - Buttons

struct VPPrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            VPHaptics.medium()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(isDisabled ? VPTheme.textSecondary : VPTheme.bgCanvas)
                } else {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Text(title)
                        .font(VPTypography.headline(16, weight: .semibold))
                }
            }
            .foregroundColor(isDisabled ? VPTheme.textSecondary : VPTheme.bgCanvas)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                    .fill(
                        isDisabled
                            ? LinearGradient(colors: [VPTheme.bgSubtle, VPTheme.bgSubtle], startPoint: .leading, endPoint: .trailing)
                            : VPTheme.goldGradient
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                    .strokeBorder(VPTheme.goldLight.opacity(isDisabled ? 0.14 : 0.45), lineWidth: 0.75)
            )
            .opacity(isDisabled ? 0.85 : 1.0)
        }
        .disabled(isDisabled || isLoading)
    }
}

struct VPSecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = VPTheme.goldPrimary
    let action: () -> Void

    var body: some View {
        Button {
            VPHaptics.light()
            action()
        } label: {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .medium))
                }
                Text(title)
                    .font(VPTypography.headline(15, weight: .medium))
            }
            .foregroundColor(tint)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                    .fill(VPTheme.bgElevated.opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                    .strokeBorder(tint.opacity(0.32), lineWidth: 0.9)
            )
        }
    }
}

// MARK: - Status Pill

struct VPStatusPill: View {
    let text: String
    var dotColor: Color = VPTheme.accentEmerald
    var textColor: Color = VPTheme.textPrimary

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
            Text(text)
                .font(VPTypography.caption(12, weight: .medium))
                .foregroundColor(textColor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(VPTheme.bgElevated)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(VPTheme.goldHairline, lineWidth: 0.6)
        )
    }
}

// MARK: - Curated Tabletop Emblem Avatars

struct VPAvatarOption: Identifiable, Hashable {
    let id: String
    let symbol: String
    let label: String
    let tint: Color

    static let all: [VPAvatarOption] = [
        VPAvatarOption(id: "crown", symbol: "crown.fill", label: "王冠", tint: Color(hex: 0xD4AF6A)),
        VPAvatarOption(id: "shield", symbol: "shield.lefthalf.filled", label: "圣盾", tint: Color(hex: 0x5B8FB9)),
        VPAvatarOption(id: "moon", symbol: "moon.stars.fill", label: "星月", tint: Color(hex: 0x9E84C9)),
        VPAvatarOption(id: "flame", symbol: "flame.fill", label: "赤焰", tint: Color(hex: 0xC85A53)),
        VPAvatarOption(id: "spade", symbol: "suit.spade.fill", label: "黑桃", tint: Color(hex: 0xC4B69C)),
        VPAvatarOption(id: "diamond", symbol: "suit.diamond.fill", label: "方片", tint: Color(hex: 0xD48A6A)),
        VPAvatarOption(id: "eye", symbol: "eye.fill", label: "先知", tint: Color(hex: 0x4E9A8E)),
        VPAvatarOption(id: "bolt", symbol: "bolt.fill", label: "雷霆", tint: Color(hex: 0xE0B85C)),
        VPAvatarOption(id: "leaf", symbol: "leaf.fill", label: "翡翠", tint: Color(hex: 0x5A9E78)),
        VPAvatarOption(id: "wand", symbol: "wand.and.stars", label: "秘法", tint: Color(hex: 0x8F7FD1)),
        VPAvatarOption(id: "hourglass", symbol: "hourglass", label: "沙漏", tint: Color(hex: 0xB89365)),
        VPAvatarOption(id: "dice", symbol: "die.face.6.fill", label: "骰王", tint: Color(hex: 0xA86B7C))
    ]

    static func option(for id: String) -> VPAvatarOption {
        all.first { $0.id == id } ?? all[0]
    }
}

struct VPAvatarView: View {
    let avatarId: String
    var size: CGFloat = 44
    var showGoldRing: Bool = false

    private var option: VPAvatarOption {
        VPAvatarOption.option(for: avatarId)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [option.tint.opacity(0.28), VPTheme.bgElevated],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Image(systemName: option.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundColor(option.tint)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle()
                .strokeBorder(
                    showGoldRing ? VPTheme.goldGradient : LinearGradient(colors: [option.tint.opacity(0.45), VPTheme.goldHairline], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: showGoldRing ? 1.8 : 0.9
                )
        )
    }
}
