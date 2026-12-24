import Foundation

enum RoomAPIError: LocalizedError {
    case invalidURL
    case serverMessage(String, statusCode: Int)
    case httpStatus(Int)
    case decodingFailed

    var isNotFound: Bool {
        switch self {
        case .serverMessage(_, let code), .httpStatus(let code):
            return code == 404
        default:
            return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "服务端地址配置无效"
        case .serverMessage(let msg, _):
            return msg
        case .httpStatus(let code):
            return "服务端返回异常状态码 (\(code))"
        case .decodingFailed:
            return "服务端响应解析失败"
        }
    }
}

final class RoomAPIClient {
    private let config: AppConfig
    private let session: URLSession

    init(config: AppConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    func fetchHealth() async throws -> HealthResponse {
        let url = config.httpBaseURL.appendingPathComponent("health")
        return try await request(url: url, method: "GET")
    }

    func createRoom(
        gameId: String,
        profile: PlayerProfile,
        maxPlayers: Int? = nil
    ) async throws -> CreateRoomResponse {
        try await createRoom(
            gameId: gameId,
            profile: profile,
            maxPlayers: maxPlayers,
            gameConfig: Optional<EmptyPayload>.none
        )
    }

    func createRoom<C: Codable>(
        gameId: String,
        profile: PlayerProfile,
        maxPlayers: Int? = nil,
        gameConfig: C?
    ) async throws -> CreateRoomResponse {
        let url = config.httpBaseURL.appendingPathComponent("api/v1/rooms")
        let body = CreateRoomRequest(
            gameId: gameId,
            hostId: profile.id,
            nickname: profile.nickname,
            avatarId: profile.avatarId,
            maxPlayers: maxPlayers,
            gameConfig: gameConfig
        )
        let data = try JSONEncoder().encode(body)
        return try await request(url: url, method: "POST", body: data)
    }

    func fetchRoomSummary(code: String) async throws -> RoomSummaryResponse {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let url = config.httpBaseURL
            .appendingPathComponent("api/v1/rooms")
            .appendingPathComponent(normalized)
        return try await request(url: url, method: "GET")
    }

    private func request<T: Decodable>(url: URL, method: String, body: Data? = nil) async throws -> T {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 10
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw RoomAPIError.httpStatus(-1)
        }
        guard (200...299).contains(http.statusCode) else {
            if let apiErr = try? JSONDecoder().decode(APIErrorResponse.self, from: data) {
                throw RoomAPIError.serverMessage(apiErr.error, statusCode: http.statusCode)
            }
            throw RoomAPIError.httpStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RoomAPIError.decodingFailed
        }
    }
}
