import SwiftUI

enum GameReleaseStatus: String, Equatable {
    case skeleton
    case playable
    case comingSoon

    var badgeText: String {
        switch self {
        case .skeleton: return "骨架已就绪"
        case .playable: return "可开局"
        case .comingSoon: return "敬请期待"
        }
    }

    var badgeColor: Color {
        switch self {
        case .skeleton: return VPTheme.goldPrimary
        case .playable: return VPTheme.accentEmerald
        case .comingSoon: return VPTheme.textSecondary
        }
    }
}

struct GameDescriptor: Identifiable, Equatable {
    let id: String
    let name: String
    let englishName: String
    let tagline: String
    let minPlayers: Int
    let maxPlayers: Int
    let recommendedMin: Int
    let recommendedMax: Int
    let durationText: String
    let symbolName: String
    let accentColor: Color
    let status: GameReleaseStatus
    let highlights: [String]

    var playerRangeText: String {
        "\(minPlayers)–\(maxPlayers) 人"
    }

    var recommendedRangeText: String {
        "推荐 \(recommendedMin)–\(recommendedMax) 人"
    }
}
