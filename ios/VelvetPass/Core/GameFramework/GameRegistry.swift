import Foundation
import SwiftUI

final class GameRegistry {
    static let shared = GameRegistry()

    private var plugins: [GamePlugin] = []
    private var pluginMap: [String: GamePlugin] = [:]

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
        plugins.map(\.descriptor)
    }

    func plugin(for id: String) -> GamePlugin? {
        pluginMap[id]
    }
}
