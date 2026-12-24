import Foundation

// MARK: - Protocol Constants

enum RoomMessageType {
    static let roomState = "room.state"
    static let roomClosed = "room.closed"
    static let playerReady = "player.ready"
    static let playerKick = "player.kick"
    static let botAdd = "bot.add"
    static let botRemove = "bot.remove"
    static let roomConfig = "room.config"
    static let gameSelect = "game.select"
    static let gameStart = "game.start"
    static let gameReturnLobby = "game.return_lobby"
    static let gameAction = "game.action"
    static let gameState = "game.state"
    static let ping = "ping"
    static let pong = "pong"
    static let error = "error"
}

// MARK: - Wire Models

struct WireEnvelope<Payload: Codable>: Codable {
    let type: String
    let payload: Payload?
    let ts: Int64

    init(type: String, payload: Payload?, ts: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        self.type = type
        self.payload = payload
        self.ts = ts
    }
}

struct EmptyPayload: Codable {}

struct RawEnvelope: Decodable {
    let type: String
    let payload: AnyCodableRaw?
    let ts: Int64?
}

/// Captures an arbitrary JSON value as raw Data so game plugins can decode their own state payloads.
struct AnyCodableRaw: Codable, Equatable {
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let jsonObject = try container.decode(JSONValue.self)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        self.data = try encoder.encode(jsonObject)
    }

    func encode(to encoder: Encoder) throws {
        let jsonObject = try JSONDecoder().decode(JSONValue.self, from: data)
        var container = encoder.singleValueContainer()
        try container.encode(jsonObject)
    }
}

enum JSONValue: Codable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([JSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: JSONValue].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .number(let n):
            if n.rounded() == n && abs(n) < Double(Int64.max) {
                try container.encode(Int64(n))
            } else {
                try container.encode(n)
            }
        case .bool(let b): try container.encode(b)
        case .object(let o): try container.encode(o)
        case .array(let a): try container.encode(a)
        case .null: try container.encodeNil()
        }
    }
}

// MARK: - Domain Models

struct RoomPlayer: Codable, Identifiable, Equatable {
    let id: String
    let nickname: String
    let avatarId: String
    let seat: Int
    let isHost: Bool
    let isReady: Bool
    let isOnline: Bool
    let isBot: Bool

    init(id: String, nickname: String, avatarId: String, seat: Int, isHost: Bool, isReady: Bool, isOnline: Bool, isBot: Bool = false) {
        self.id = id
        self.nickname = nickname
        self.avatarId = avatarId
        self.seat = seat
        self.isHost = isHost
        self.isReady = isReady
        self.isOnline = isOnline
        self.isBot = isBot
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        nickname = try c.decode(String.self, forKey: .nickname)
        avatarId = try c.decode(String.self, forKey: .avatarId)
        seat = try c.decode(Int.self, forKey: .seat)
        isHost = try c.decode(Bool.self, forKey: .isHost)
        isReady = try c.decode(Bool.self, forKey: .isReady)
        isOnline = try c.decode(Bool.self, forKey: .isOnline)
        isBot = try c.decodeIfPresent(Bool.self, forKey: .isBot) ?? false
    }
}

struct ServerGameMeta: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let englishName: String
    let tagline: String
    let minPlayers: Int
    let maxPlayers: Int
    let recommendedMin: Int
    let recommendedMax: Int
    let durationText: String
    let status: String
}

struct RoomState: Codable, Equatable {
    let roomCode: String
    let status: String // "waiting" | "playing"
    let hostId: String
    let gameId: String
    let gameMeta: ServerGameMeta
    let maxPlayers: Int
    let gameConfig: AnyCodableRaw?
    let players: [RoomPlayer]
    let createdAt: Int64

    var isPlaying: Bool { status == "playing" }

    var decodedAvalonConfig: AvalonGameConfig? {
        guard gameId == "avalon", let raw = gameConfig?.data else { return nil }
        return try? JSONDecoder().decode(AvalonGameConfig.self, from: raw)
    }
}

struct ServerErrorPayload: Codable, Equatable {
    let code: String
    let message: String
}

struct PlayerReadyPayload: Codable {
    let ready: Bool
}

struct PlayerKickPayload: Codable {
    let targetPlayerId: String
}

struct BotAddPayload: Codable {
    let count: Int
}

struct BotRemovePayload: Codable {
    let botId: String?
}

struct GameSelectPayload: Codable {
    let gameId: String
}

struct RoomConfigPayload<Config: Codable>: Codable {
    let maxPlayers: Int?
    let gameConfig: Config?
}

struct GameStartPayload<Config: Codable>: Codable {
    let allowPreviewMode: Bool
    let config: Config?
}

struct GameActionPayload<DataPayload: Codable>: Codable {
    let action: String
    let data: DataPayload?
}

// MARK: - REST Responses

struct HealthResponse: Codable {
    let status: String
    let service: String
    let version: String
    let gitCommit: String?
    let buildTime: String?
    let activeRooms: Int
    let uptimeSec: Int64
    let games: [ServerGameMeta]
}

struct CreateRoomRequest<Config: Codable>: Codable {
    let gameId: String
    let hostId: String
    let nickname: String
    let avatarId: String
    let maxPlayers: Int?
    let gameConfig: Config?
}

struct CreateRoomResponse: Codable {
    let roomCode: String
    let gameId: String
    let gameMeta: ServerGameMeta
    let maxPlayers: Int?
    let gameConfig: AnyCodableRaw?
}

struct RoomSummaryResponse: Codable {
    let roomCode: String
    let status: String
    let gameId: String
    let gameMeta: ServerGameMeta
    let playerCount: Int
    let maxPlayers: Int
}

struct RoomClosedPayload: Codable {
    let reason: String
}

struct APIErrorResponse: Codable {
    let error: String
}
