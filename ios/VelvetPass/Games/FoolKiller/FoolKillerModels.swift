import Foundation

// MARK: - Fool Killer Config

struct FoolKillerGameConfig: Codable, Equatable {
    var playerCount: Int
    var killerCount: Int
    var totalBullets: Int
    var targetKills: Int
    var debugBossId: String?
    var debugKillerId: String?

    init(
        playerCount: Int,
        killerCount: Int = 1,
        totalBullets: Int = 4,
        targetKills: Int = 3,
        debugBossId: String? = nil,
        debugKillerId: String? = nil
    ) {
        self.playerCount = playerCount
        self.killerCount = killerCount
        self.totalBullets = totalBullets
        self.targetKills = targetKills
        self.debugBossId = debugBossId
        self.debugKillerId = debugKillerId
    }

    enum CodingKeys: String, CodingKey {
        case playerCount
        case killerCount
        case totalBullets
        case targetKills
        case debugBossId
        case debugKillerId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.playerCount = try c.decodeIfPresent(Int.self, forKey: .playerCount) ?? 6
        self.killerCount = try c.decodeIfPresent(Int.self, forKey: .killerCount) ?? 1
        self.totalBullets = try c.decodeIfPresent(Int.self, forKey: .totalBullets) ?? 4
        self.targetKills = try c.decodeIfPresent(Int.self, forKey: .targetKills) ?? 3
        self.debugBossId = try c.decodeIfPresent(String.self, forKey: .debugBossId)
        self.debugKillerId = try c.decodeIfPresent(String.self, forKey: .debugKillerId)
    }

    static func recommended(for count: Int) -> FoolKillerGameConfig {
        let clamped = min(max(count, 5), 10)
        let isFive = clamped == 5
        return FoolKillerGameConfig(
            playerCount: clamped,
            killerCount: 1,
            totalBullets: isFive ? 3 : 4,
            targetKills: isFive ? 2 : 3
        )
    }

    var bossCount: Int { 1 }
    var evilCount: Int { bossCount + killerCount }
    var goodCount: Int { max(0, playerCount - evilCount) }

    var isValid: Bool { validationMessage == nil }

    var validationMessage: String? {
        if playerCount < 5 || playerCount > 10 {
            return "人数需在 5–10 人之间"
        }
        return nil
    }

    mutating func adjust(forPlayerCount newCount: Int) {
        playerCount = min(max(newCount, 5), 10)
        killerCount = 1
        let isFive = playerCount == 5
        totalBullets = isFive ? 3 : 4
        targetKills = isFive ? 2 : 3
    }
}

extension RoomState {
    var decodedFoolKillerConfig: FoolKillerGameConfig? {
        guard gameId == "fool_killer", let raw = gameConfig?.data else { return nil }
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
    let category: String
    let title: String
    let hint: String

    var categoryLabel: String {
        category == "action" ? "接头动作" : "口头暗语"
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
        case "assassinated": return "已出局·禁言"
        case "friendly_fire": return "被误杀"
        case "voted_out": return "被投出"
        default: return nil
        }
    }
}

struct FoolKillerPrivateInfo: Codable, Equatable {
    let role: FoolKillerRoleInfo
    let secretSignal: FoolKillerSecretSignal?
    let currentTargetId: String?
    let selectableTargetIds: [String]?
    let canVote: Bool
    let hasVoted: Bool
    let myVoteTarget: String?
}

struct FoolKillerShotOutcome: Codable, Equatable {
    let round: Int
    let hit: Bool
    let friendlyFire: Bool
    let eliminatedId: String?
    let bulletsLeft: Int
    let totalKills: Int
    let summary: String
}

struct FoolKillerVoteRecord: Codable, Equatable {
    let voterId: String
    let targetId: String
}

struct FoolKillerVoteOutcome: Codable, Equatable {
    let records: [FoolKillerVoteRecord]
    let tally: [String: Int]
    let abstainCount: Int
    let isTie: Bool
    let eliminatedId: String?
    let bossCaught: Bool
    let summary: String
}

struct FoolKillerRevealedRole: Codable, Equatable {
    let playerId: String
    let role: FoolKillerRoleInfo
}

struct FoolKillerGameState: Codable, Equatable {
    let gameId: String
    let roomCode: String
    let phase: String
    let currentRound: Int
    let serverNow: Int64?
    let phaseStartedAt: Int64
    let briefingUnlockAt: Int64
    let wakeUpAt: Int64?
    let config: FoolKillerGameConfig
    let players: [FoolKillerPlayerStatus]
    let aliveCount: Int
    let bulletsLeft: Int
    let totalBullets: Int
    let successfulKills: Int
    let targetKills: Int
    let myPrivate: FoolKillerPrivateInfo
    let briefingReadyIds: [String]
    let votedPlayerIds: [String]
    let lastShotOutcome: FoolKillerShotOutcome?
    let shotHistory: [FoolKillerShotOutcome]
    let voteOutcome: FoolKillerVoteOutcome?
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
