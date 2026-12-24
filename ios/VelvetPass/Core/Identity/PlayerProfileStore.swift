import Foundation
import Combine

struct PlayerProfile: Codable, Equatable {
    let id: String
    var nickname: String
    var avatarId: String
    var sessionToken: String = ""

    var isConfigured: Bool {
        !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Persists a frictionless guest identity locally so friends can create or join
/// a room in seconds without registration.
final class PlayerProfileStore: ObservableObject {
    private enum Keys {
        static let playerId = "vp.player.id"
        static let nickname = "vp.player.nickname"
        static let avatarId = "vp.player.avatarId"
        static let sessionToken = "vp.player.sessionToken"
    }

    @Published private(set) var profile: PlayerProfile
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let existingId: String
        if let saved = defaults.string(forKey: Keys.playerId), !saved.isEmpty {
            existingId = saved
        } else {
            existingId = UUID().uuidString
            defaults.set(existingId, forKey: Keys.playerId)
        }
        let existingToken: String
        if let savedToken = defaults.string(forKey: Keys.sessionToken), !savedToken.isEmpty {
            existingToken = savedToken
        } else {
            existingToken = UUID().uuidString
            defaults.set(existingToken, forKey: Keys.sessionToken)
        }
        let nickname = defaults.string(forKey: Keys.nickname) ?? ""
        let avatarId = defaults.string(forKey: Keys.avatarId) ?? "crown"
        self.profile = PlayerProfile(
            id: existingId,
            nickname: nickname,
            avatarId: avatarId,
            sessionToken: existingToken
        )
    }

    func update(nickname: String, avatarId: String) {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        profile.nickname = String(trimmed.prefix(16))
        profile.avatarId = avatarId
        defaults.set(profile.nickname, forKey: Keys.nickname)
        defaults.set(profile.avatarId, forKey: Keys.avatarId)
    }
}
