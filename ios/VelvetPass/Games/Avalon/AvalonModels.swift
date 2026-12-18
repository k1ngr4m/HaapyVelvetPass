import Foundation

// MARK: - Avalon Host Configuration

struct AvalonGameConfig: Codable, Equatable {
    var includePercival: Bool = true
    var includeMorgana: Bool = true
    var includeMordred: Bool = false
    var includeOberon: Bool = false
    var ladyOfLake: Bool = false
    var useDefault: Bool = false

    static func recommended(for playerCount: Int) -> AvalonGameConfig {
        switch playerCount {
        case ...6:
            return AvalonGameConfig(includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: false, ladyOfLake: false)
        case 7:
            return AvalonGameConfig(includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: true, ladyOfLake: true)
        case 8, 9:
            return AvalonGameConfig(includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: false, ladyOfLake: true)
        default:
            return AvalonGameConfig(includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: true, ladyOfLake: true)
        }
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
