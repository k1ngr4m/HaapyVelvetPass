import SwiftUI

/// Dark Luxury ("暗夜黑金") design tokens for VelvetPass (过牌).
enum VPTheme {
    // MARK: - Surfaces
    static let bgCanvas = Color(hex: 0x0A0B0E)
    static let bgSurface = Color(hex: 0x12141A)
    static let bgElevated = Color(hex: 0x1A1D26)
    static let bgSubtle = Color(hex: 0x222633)

    // MARK: - Champagne Gold Accents
    static let goldPrimary = Color(hex: 0xD4AF6A)
    static let goldLight = Color(hex: 0xF0D9A8)
    static let goldMuted = Color(hex: 0x8C7244)
    static let goldHairline = Color(hex: 0xD4AF6A).opacity(0.24)

    // MARK: - Typography Ink
    static let textPrimary = Color(hex: 0xF5F2EB)
    static let textSecondary = Color(hex: 0x9B968B)
    static let textTertiary = Color(hex: 0x5F5B54)

    // MARK: - Semantic / Faction Accents
    static let accentGood = Color(hex: 0x4E7FA8)
    static let accentEvil = Color(hex: 0xA8424B)
    static let accentEmerald = Color(hex: 0x3D8B6E)

    // MARK: - Gradients
    static let goldGradient = LinearGradient(
        colors: [goldLight, goldPrimary, goldMuted],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let goldBorderGradient = LinearGradient(
        colors: [
            goldLight.opacity(0.45),
            goldPrimary.opacity(0.18),
            goldMuted.opacity(0.08)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cardSurfaceGradient = LinearGradient(
        colors: [
            Color(hex: 0x171A22),
            Color(hex: 0x101218)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // MARK: - Spacing & Radii
    static let cardRadius: CGFloat = 20
    static let controlRadius: CGFloat = 14
    static let pagePadding: CGFloat = 20
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
