import Foundation
import SwiftUI

final class GameRegistry {
    static let shared = GameRegistry()

    private var plugins: [GamePlugin] = []
    private var pluginMap: [String: GamePlugin] = [:]

    /// Showcase cards for upcoming games to communicate the multi-game tabletop architecture.
    let upcomingShowcase: [GameDescriptor] = [
        GameDescriptor(
            id: "werewolf_preview",
            name: "暗夜狼人杀",
            englishName: "Nocturne Werewolf",
            tagline: "AI 法官自动主持夜晚睁眼与警长竞选",
            minPlayers: 6,
            maxPlayers: 12,
            recommendedMin: 8,
            recommendedMax: 12,
            durationText: "30–50 分钟",
            symbolName: "moon.stars.fill",
            accentColor: Color(hex: 0x8F7FD1),
            status: .comingSoon,
            highlights: ["全自动语音法官", "自定义板子"]
        ),
        GameDescriptor(
            id: "undercover_preview",
            name: "谁是卧底",
            englishName: "Hidden Word",
            tagline: "海量词库自动发词，聚会破冰神器",
            minPlayers: 4,
            maxPlayers: 12,
            recommendedMin: 5,
            recommendedMax: 8,
            durationText: "10–15 分钟",
            symbolName: "eye.trianglebadge.exclamationmark",
            accentColor: Color(hex: 0x4E9A8E),
            status: .comingSoon,
            highlights: ["3 秒极速开局", "支持白板角色"]
        )
    ]

    init() {
        register(AvalonPlugin())
        register(FoolKillerPlugin())
    }

    func register(_ plugin: GamePlugin) {
        if pluginMap[plugin.id] == nil {
            plugins.append(plugin)
        }
        pluginMap[plugin.id] = plugin
    }

    var allPlugins: [GamePlugin] { plugins }

    var allDescriptors: [GameDescriptor] {
        plugins.map(\.descriptor) + upcomingShowcase
    }

    func plugin(for id: String) -> GamePlugin? {
        pluginMap[id]
    }
}
