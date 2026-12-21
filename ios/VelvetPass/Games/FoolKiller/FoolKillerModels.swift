import Foundation

// MARK: - Fool Killer Config

struct FoolKillerGameConfig: Codable, Equatable {
    var playerCount: Int
    var killerCount: Int
    var mingleSeconds: Int
    var discussSeconds: Int

    static func recommended(for count: Int) -> FoolKillerGameConfig {
        let clamped = min(max(count, 4), 10)
        return FoolKillerGameConfig(
            playerCount: clamped,
            killerCount: 1,
            mingleSeconds: 60,
            discussSeconds: 120
        )
    }

    var bossCount: Int { 1 }
    var evilCount: Int { bossCount + killerCount }
    var goodCount: Int { max(0, playerCount - evilCount) }
    var allowsTwoKillers: Bool { playerCount >= 8 }

    var isValid: Bool { validationMessage == nil }

    var validationMessage: String? {
        if playerCount < 4 || playerCount > 10 {
            return "人数需在 4–10 人之间"
        }
        if killerCount < 1 || killerCount > 2 {
            return "杀手人数需为 1 或 2 名"
        }
        if playerCount < 8 && killerCount > 1 {
            return "8–10 人局才支持配置 2 名杀手"
        }
        if evilCount > goodCount {
            return "杀手阵营人数不能多于好人"
        }
        return nil
    }

    mutating func adjust(forPlayerCount newCount: Int) {
        let clamped = min(max(newCount, 4), 10)
        playerCount = clamped
        if clamped < 8 && killerCount > 1 {
            killerCount = 1
        }
    }
}

extension RoomState {
    var decodedFoolKillerConfig: FoolKillerGameConfig? {
        guard let raw = gameConfig?.data else { return nil }
        return try? JSONDecoder().decode(FoolKillerGameConfig.self, from: raw)
    }
}

// MARK: - Fool Killer Live State Models

struct FoolKillerRoleInfo: Codable, Equatable {
    let id: String
    let name: String
    let faction: String
    let description: String

    var isEvil: Bool { faction == "evil" }
    var isBoss: Bool { id == "boss" }
    var isKiller: Bool { id == "killer" }
}

struct FoolKillerSecretSignal: Codable, Equatable {
    let id: String
    let category: String // "action" | "phrase"
    let title: String
    let hint: String

    var categoryLabel: String {
        category == "action" ? "肢体暗号" : "口头暗语"
    }
}

struct FoolKillerPlayerStatus: Codable, Identifiable, Equatable {
    let id: String
    let nickname: String
    let avatarId: String
    let seat: Int
    let isHost: Bool
    let isBot: Bool
    let alive: Bool
    let elimReason: String?

    var elimBadgeText: String? {
        switch elimReason {
        case "assassinated": return "遭暗杀"
        case "friendly_fire": return "被误杀"
        case "voted_out": return "被放逐"
        default: return nil
        }
    }
}

struct FoolKillerPrivateInfo: Codable, Equatable {
    let role: FoolKillerRoleInfo
    let secretSignal: FoolKillerSecretSignal?
    let linked: Bool
    let linkedPartnerIds: [String]?
    let myLinkGuess: String?
    let bossMarkedTargetId: String?
    let hasSubmitted: Bool
    let myNightTarget: String?
    let myVoteTarget: String?
    let hasVoted: Bool
}

struct FoolKillerNightOutcome: Codable, Equatable {
    let round: Int
    let eliminatedIds: [String]
    let friendlyFire: Bool
    let friendlyKiller: String?
    let summary: String
}

struct FoolKillerVoteRecord: Codable, Equatable {
    let voterId: String
    let targetId: String
}

struct FoolKillerVoteOutcome: Codable, Equatable {
    let round: Int
    let records: [FoolKillerVoteRecord]
    let tally: [String: Int]
    let abstainCount: Int
    let isTie: Bool
    let eliminatedId: String?
    let summary: String
}

struct FoolKillerRoundSummary: Codable, Equatable {
    let round: Int
    let nightOutcome: FoolKillerNightOutcome?
    let voteOutcome: FoolKillerVoteOutcome?
}

struct FoolKillerRevealedRole: Codable, Equatable {
    let playerId: String
    let role: FoolKillerRoleInfo
    let linked: Bool?
}

struct FoolKillerGameState: Codable, Equatable {
    let gameId: String
    let roomCode: String
    let phase: String
    let currentRound: Int
    let phaseStartedAt: Int64
    let config: FoolKillerGameConfig
    let players: [FoolKillerPlayerStatus]
    let aliveCount: Int
    let myPrivate: FoolKillerPrivateInfo
    let briefingReadyIds: [String]
    let nightSubmittedIds: [String]
    let votedPlayerIds: [String]
    let lastNightOutcome: FoolKillerNightOutcome?
    let lastVoteOutcome: FoolKillerVoteOutcome?
    let roundHistory: [FoolKillerRoundSummary]
    let winner: String?
    let winReason: String?
    let friendlyFireEnd: Bool?
    let revealedSignal: FoolKillerSecretSignal?
    let revealedRoles: [FoolKillerRevealedRole]?
    let voiceCue: AvalonVoiceCue
    let historyLog: [String]

    func player(by id: String) -> FoolKillerPlayerStatus? {
        players.first { $0.id == id }
    }

    func playerLabel(by id: String) -> String {
        guard let p = player(by: id) else { return id }
        return "\(p.seat)号 \(p.nickname)"
    }
}
