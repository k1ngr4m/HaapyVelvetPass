import SwiftUI
import UIKit

/// Supported visual appearance modes for VelvetPass.
enum VPAppearanceMode: String, CaseIterable, Identifiable {
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }

    var subtitle: String {
        switch self {
        case .light: return "暖玉鎏金 · 明亮通透"
        case .dark: return "暗夜黑金 · 沉静聚会"
        }
    }

    var symbolName: String {
        switch self {
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    var colorScheme: ColorScheme {
        switch self {
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Persists and publishes the user's selected appearance mode.
final class VPThemeStore: ObservableObject {
    private static let storageKey = "vp.appearance.mode"

    @Published var mode: VPAppearanceMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: Self.storageKey)
        }
    }

    init(defaults: UserDefaults = .standard) {
        if let raw = defaults.string(forKey: Self.storageKey),
           let saved = VPAppearanceMode(rawValue: raw) {
            self.mode = saved
        } else {
            self.mode = .dark
        }
    }

    var colorScheme: ColorScheme {
        mode.colorScheme
    }

    func setMode(_ newMode: VPAppearanceMode) {
        guard mode != newMode else { return }
        mode = newMode
    }
}

/// Dual-mode Luxury ("暗夜黑金" Dark & "暖玉鎏金" Light) design tokens for VelvetPass (过牌).
enum VPTheme {
    // MARK: - Surfaces
    static let bgCanvas = Color.vpDynamic(dark: 0x0A0B0E, light: 0xF6F3EC)
    static let bgSurface = Color.vpDynamic(dark: 0x12141A, light: 0xFFFFFF)
    static let bgElevated = Color.vpDynamic(dark: 0x1A1D26, light: 0xEFEAE0)
    static let bgSubtle = Color.vpDynamic(dark: 0x222633, light: 0xE3DCD0)
    static let tabBarBackground = Color.vpDynamic(
        dark: 0x0E1016, darkAlpha: 0.95,
        light: 0xFFFDF9, lightAlpha: 0.95
    )

    // MARK: - Champagne Gold Accents
    static let goldPrimary = Color.vpDynamic(dark: 0xD4AF6A, light: 0xA97E34)
    static let goldLight = Color.vpDynamic(dark: 0xF0D9A8, light: 0x8F6824)
    static let goldMuted = Color.vpDynamic(dark: 0x8C7244, light: 0x75551C)
    static let goldHairline = Color.vpDynamic(
        dark: 0xD4AF6A, darkAlpha: 0.24,
        light: 0xA97E34, lightAlpha: 0.24
    )

    // MARK: - Typography Ink
    static let textPrimary = Color.vpDynamic(dark: 0xF5F2EB, light: 0x1C1A17)
    static let textSecondary = Color.vpDynamic(dark: 0x9B968B, light: 0x666056)
    static let textTertiary = Color.vpDynamic(dark: 0x5F5B54, light: 0x9A9388)
    /// Always-light text rendered on top of solid faction/status backgrounds (good/evil/toast).
    static let onAccentText = Color(hex: 0xFAF8F4)

    // MARK: - Semantic / Faction Accents
    static let accentGood = Color.vpDynamic(dark: 0x4E7FA8, light: 0x346690)
    static let accentEvil = Color.vpDynamic(dark: 0xA8424B, light: 0xB83B46)
    static let accentEmerald = Color.vpDynamic(dark: 0x3D8B6E, light: 0x2B7A5E)

    // MARK: - Card & Elevation Shadows
    static let cardSurfaceTop = Color.vpDynamic(dark: 0x171A22, light: 0xFFFFFF)
    static let cardSurfaceBottom = Color.vpDynamic(dark: 0x101218, light: 0xFBF8F2)
    static let cardShadow = Color.vpDynamic(
        dark: 0x000000, darkAlpha: 0.38,
        light: 0x2D2314, lightAlpha: 0.09
    )

    // MARK: - Gradients
    static var goldGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.vpDynamic(dark: 0xF0D9A8, light: 0xC79C4A),
                goldPrimary,
                Color.vpDynamic(dark: 0x8C7244, light: 0x876120)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var goldBorderGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.vpDynamic(dark: 0xF0D9A8, darkAlpha: 0.45, light: 0xA97E34, lightAlpha: 0.36),
                Color.vpDynamic(dark: 0xD4AF6A, darkAlpha: 0.18, light: 0xA97E34, lightAlpha: 0.16),
                Color.vpDynamic(dark: 0x8C7244, darkAlpha: 0.08, light: 0xA97E34, lightAlpha: 0.07)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var cardSurfaceGradient: LinearGradient {
        LinearGradient(
            colors: [cardSurfaceTop, cardSurfaceBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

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

    static func vpDynamic(
        dark: UInt32,
        darkAlpha: CGFloat = 1.0,
        light: UInt32,
        lightAlpha: CGFloat = 1.0
    ) -> Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .light {
                return UIColor(vpHex: light, alpha: lightAlpha)
            }
            return UIColor(vpHex: dark, alpha: darkAlpha)
        })
    }
}

private extension UIColor {
    convenience init(vpHex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((vpHex >> 16) & 0xFF) / 255.0
        let g = CGFloat((vpHex >> 8) & 0xFF) / 255.0
        let b = CGFloat(vpHex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}
