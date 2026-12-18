import Foundation

// MARK: - Avalon Role Definitions & Host Configuration

struct AvalonRoleOption: Identifiable, Equatable {
    let id: String
    let name: String
    let faction: String // "good" | "evil"
    let subtitle: String
    let isUnique: Bool

    var isEvil: Bool { faction == "evil" }

    static let all: [AvalonRoleOption] = [
        AvalonRoleOption(id: "merlin", name: "梅林", faction: "good", subtitle: "知晓所有坏人（除莫德雷德）", isUnique: true),
        AvalonRoleOption(id: "percival", name: "派西维尔", faction: "good", subtitle: "看到梅林与莫甘娜候选", isUnique: true),
        AvalonRoleOption(id: "loyal_servant", name: "亚瑟忠臣", faction: "good", subtitle: "普通蓝方骑士，可配置多名", isUnique: false),
        AvalonRoleOption(id: "assassin", name: "刺客", faction: "evil", subtitle: "终局拥有一次刺杀梅林机会", isUnique: true),
        AvalonRoleOption(id: "morgana", name: "莫甘娜", faction: "evil", subtitle: "伪装成梅林干扰派西维尔", isUnique: true),
        AvalonRoleOption(id: "mordred", name: "莫德雷德", faction: "evil", subtitle: "梅林无法在夜晚看到你", isUnique: true),
        AvalonRoleOption(id: "oberon", name: "奥伯伦", faction: "evil", subtitle: "独行坏人，不与红方互认", isUnique: true),
        AvalonRoleOption(id: "minion", name: "莫德雷德爪牙", faction: "evil", subtitle: "普通红方随从，可配置多名", isUnique: false),
    ]

    static let goodRoles: [AvalonRoleOption] = all.filter { !$0.isEvil }
    static let evilRoles: [AvalonRoleOption] = all.filter { $0.isEvil }
}

struct AvalonGameConfig: Codable, Equatable {
    var playerCount: Int = 6
    var roleCounts: [String: Int] = [:]
    var includePercival: Bool = true
    var includeMorgana: Bool = true
    var includeMordred: Bool = false
    var includeOberon: Bool = false
    var ladyOfLake: Bool = false
    var useDefault: Bool = false

    enum CodingKeys: String, CodingKey {
        case playerCount
        case roleCounts
        case includePercival
        case includeMorgana
        case includeMordred
        case includeOberon
        case ladyOfLake
        case useDefault
    }

    init(
        playerCount: Int = 6,
        roleCounts: [String: Int]? = nil,
        includePercival: Bool = true,
        includeMorgana: Bool = true,
        includeMordred: Bool = false,
        includeOberon: Bool = false,
        ladyOfLake: Bool = false,
        useDefault: Bool = false
    ) {
        let clamped = min(max(playerCount, 5), 10)
        self.playerCount = clamped
        self.includePercival = includePercival
        self.includeMorgana = includeMorgana
        self.includeMordred = includeMordred
        self.includeOberon = includeOberon
        self.ladyOfLake = ladyOfLake
        self.useDefault = useDefault
        if let roleCounts, !roleCounts.isEmpty {
            self.roleCounts = Self.normalizedCounts(roleCounts)
            self.syncLegacyFlags()
        } else {
            self.roleCounts = Self.defaultCounts(
                for: clamped,
                includePercival: includePercival,
                includeMorgana: includeMorgana,
                includeMordred: includeMordred,
                includeOberon: includeOberon
            )
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedCount = try c.decodeIfPresent(Int.self, forKey: .playerCount) ?? 6
        let clamped = min(max(decodedCount, 5), 10)
        let decodedRoleCounts = try c.decodeIfPresent([String: Int].self, forKey: .roleCounts)
        let percival = try c.decodeIfPresent(Bool.self, forKey: .includePercival) ?? true
        let morgana = try c.decodeIfPresent(Bool.self, forKey: .includeMorgana) ?? true
        let mordred = try c.decodeIfPresent(Bool.self, forKey: .includeMordred) ?? false
        let oberon = try c.decodeIfPresent(Bool.self, forKey: .includeOberon) ?? false
        let lady = try c.decodeIfPresent(Bool.self, forKey: .ladyOfLake) ?? false
        let useDef = try c.decodeIfPresent(Bool.self, forKey: .useDefault) ?? false

        self.init(
            playerCount: clamped,
            roleCounts: decodedRoleCounts,
            includePercival: percival,
            includeMorgana: morgana,
            includeMordred: mordred,
            includeOberon: oberon,
            ladyOfLake: lady,
            useDefault: useDef
        )
    }

    static func standardSplit(for playerCount: Int) -> (good: Int, evil: Int) {
        switch playerCount {
        case 5: return (3, 2)
        case 6: return (4, 2)
        case 7: return (4, 3)
        case 8: return (5, 3)
        case 9: return (6, 3)
        default: return (6, 4)
        }
    }

    private static func normalizedCounts(_ input: [String: Int]) -> [String: Int] {
        var result: [String: Int] = [:]
        for role in AvalonRoleOption.all {
            result[role.id] = max(0, input[role.id] ?? 0)
        }
        return result
    }

    private static func defaultCounts(
        for playerCount: Int,
        includePercival: Bool,
        includeMorgana: Bool,
        includeMordred: Bool,
        includeOberon: Bool
    ) -> [String: Int] {
        let split = standardSplit(for: playerCount)
        var counts = normalizedCounts([:])

        var goodUsed = 1
        counts["merlin"] = 1
        if includePercival && goodUsed < split.good {
            counts["percival"] = 1
            goodUsed += 1
        }
        counts["loyal_servant"] = max(0, split.good - goodUsed)

        var evilUsed = 1
        counts["assassin"] = 1
        if includeMorgana && evilUsed < split.evil {
            counts["morgana"] = 1
            evilUsed += 1
        }
        if includeMordred && evilUsed < split.evil {
            counts["mordred"] = 1
            evilUsed += 1
        }
        if includeOberon && evilUsed < split.evil {
            counts["oberon"] = 1
            evilUsed += 1
        }
        counts["minion"] = max(0, split.evil - evilUsed)
        return counts
    }

    static func recommended(for playerCount: Int) -> AvalonGameConfig {
        let n = min(max(playerCount, 5), 10)
        switch n {
        case 5, 6:
            return AvalonGameConfig(playerCount: n, includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: false, ladyOfLake: false)
        case 7:
            return AvalonGameConfig(playerCount: n, includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: true, ladyOfLake: true)
        case 8, 9:
            return AvalonGameConfig(playerCount: n, includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: false, ladyOfLake: true)
        default:
            return AvalonGameConfig(playerCount: n, includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: true, ladyOfLake: true)
        }
    }

    func count(for roleId: String) -> Int {
        roleCounts[roleId] ?? 0
    }

    var goodCount: Int {
        AvalonRoleOption.goodRoles.reduce(0) { $0 + count(for: $1.id) }
    }

    var evilCount: Int {
        AvalonRoleOption.evilRoles.reduce(0) { $0 + count(for: $1.id) }
    }

    var totalRoles: Int {
        goodCount + evilCount
    }

    var isValid: Bool {
        totalRoles == playerCount && goodCount >= 1 && evilCount >= 1
    }

    var validationMessage: String? {
        if totalRoles < playerCount {
            return "还需增加 \(playerCount - totalRoles) 个角色（当前 \(totalRoles)/\(playerCount)）"
        }
        if totalRoles > playerCount {
            return "已超出 \(totalRoles - playerCount) 个角色（当前 \(totalRoles)/\(playerCount)）"
        }
        if goodCount < 1 || evilCount < 1 {
            return "蓝方与红方阵营各至少需要 1 名角色"
        }
        return nil
    }

    var activeRoleSummaryItems: [(name: String, count: Int, isEvil: Bool)] {
        AvalonRoleOption.all.compactMap { role in
            let c = count(for: role.id)
            return c > 0 ? (role.name, c, role.isEvil) : nil
        }
    }

    mutating func syncLegacyFlags() {
        includePercival = count(for: "percival") > 0
        includeMorgana = count(for: "morgana") > 0
        includeMordred = count(for: "mordred") > 0
        includeOberon = count(for: "oberon") > 0
        useDefault = false
    }

    mutating func setCount(_ newCount: Int, for roleId: String) {
        guard let role = AvalonRoleOption.all.first(where: { $0.id == roleId }) else { return }
        let maxAllowed = role.isUnique ? 1 : playerCount
        let clamped = min(max(newCount, 0), maxAllowed)
        let old = count(for: roleId)
        guard clamped != old else { return }

        roleCounts[roleId] = clamped

        // When toggling a unique special role, automatically balance the base filler role if possible.
        if role.isUnique {
            let fillerId = role.isEvil ? "minion" : "loyal_servant"
            let delta = clamped - old
            let fillerCount = count(for: fillerId)
            if delta > 0 && fillerCount >= delta {
                roleCounts[fillerId] = fillerCount - delta
            } else if delta < 0 && totalRoles < playerCount {
                roleCounts[fillerId] = fillerCount + (-delta)
            }
        }

        syncLegacyFlags()
    }
}

// MARK: - Avalon Server State Models

struct AvalonRoleInfo: Codable, Equatable {
    let id: String
    let name: String
    let englishName: String
    let faction: String // "good" | "evil"
    let description: String

    var isEvil: Bool { faction == "evil" }
}

struct AvalonVisionHint: Codable, Equatable, Identifiable {
    var id: String { playerId }
    let playerId: String
    let label: String
    let tone: String // "evil" | "mystic"
}

struct AvalonQuestOutcome: Codable, Equatable, Identifiable {
    var id: Int { round }
    let round: Int
    let teamSize: Int
    let failsRequired: Int
    let status: String // "pending" | "success" | "fail"
    let failCount: Int
    let successCount: Int
    let teamIds: [String]?
}

struct AvalonVoteRecord: Codable, Equatable, Identifiable {
    var id: String { playerId }
    let playerId: String
    let approve: Bool
}

struct AvalonLadyResult: Codable, Equatable {
    let holderId: String
    let targetId: String
    let faction: String // "good" | "evil"
}

struct AvalonRevealedRole: Codable, Equatable, Identifiable {
    var id: String { playerId }
    let playerId: String
    let role: AvalonRoleInfo
}

struct AvalonVoiceCue: Codable, Equatable {
    let id: Int
    let text: String
    let sequence: [String]?
}

struct AvalonGameState: Codable, Equatable {
    let gameId: String
    let roomCode: String
    let phase: String
    let currentRound: Int
    let leaderId: String
    let rejectCount: Int
    let quests: [AvalonQuestOutcome]
    let players: [RoomPlayer]
    let config: AvalonGameConfig
    let myRole: AvalonRoleInfo
    let myVision: [AvalonVisionHint]?
    let nightReadyIds: [String]
    let nightScript: [String]
    let proposedTeamIds: [String]?
    let votedPlayerIds: [String]
    let lastVoteResult: [AvalonVoteRecord]?
    let lastVotePassed: Bool
    let questSubmittedIds: [String]
    let lastQuestCards: [Bool]?
    let ladyHolderId: String?
    let ladyUsedIds: [String]?
    let myLadyResult: AvalonLadyResult?
    let assassinId: String?
    let assassinatedId: String?
    let winner: String?
    let winReason: String?
    let revealedRoles: [AvalonRevealedRole]?
    let voiceCue: AvalonVoiceCue
    let historyLog: [String]

    var currentQuest: AvalonQuestOutcome? {
        quests.first(where: { $0.round == currentRound })
    }

    func player(for id: String) -> RoomPlayer? {
        players.first(where: { $0.id == id })
    }

    func vision(for playerId: String) -> AvalonVisionHint? {
        myVision?.first(where: { $0.playerId == playerId })
    }
}

// MARK: - Outbound Avalon Action Payloads

struct AvalonProposeTeamPayload: Codable {
    let teamIds: [String]
}

struct AvalonVotePayload: Codable {
    let approve: Bool
}

struct AvalonQuestSubmitPayload: Codable {
    let success: Bool
}

struct AvalonTargetPayload: Codable {
    let targetId: String
}
