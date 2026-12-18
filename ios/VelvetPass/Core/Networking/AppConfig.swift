import Foundation
import Combine

/// Holds runtime server endpoint configuration.
final class AppConfig: ObservableObject {
    private static let hostKey = "vp.server.host"
    private static let portKey = "vp.server.port"

    static let defaultHost = "49.235.23.27"
    static let defaultPort = 18421

    @Published var serverHost: String {
        didSet { UserDefaults.standard.set(serverHost, forKey: Self.hostKey) }
    }

    @Published var serverPort: Int {
        didSet { UserDefaults.standard.set(serverPort, forKey: Self.portKey) }
    }

    init() {
        let savedHost = UserDefaults.standard.string(forKey: Self.hostKey)
        let savedPort = UserDefaults.standard.integer(forKey: Self.portKey)
        self.serverHost = (savedHost?.isEmpty == false) ? savedHost! : Self.defaultHost
        self.serverPort = savedPort > 0 ? savedPort : Self.defaultPort
    }

    var httpBaseURL: URL {
        URL(string: "http://\(serverHost):\(serverPort)")!
    }

    func webSocketURL(roomCode: String, profile: PlayerProfile) -> URL? {
        var components = URLComponents()
        components.scheme = "ws"
        components.host = serverHost
        components.port = serverPort
        components.path = "/ws"
        components.queryItems = [
            URLQueryItem(name: "room", value: roomCode),
            URLQueryItem(name: "playerId", value: profile.id),
            URLQueryItem(name: "name", value: profile.nickname),
            URLQueryItem(name: "avatar", value: profile.avatarId)
        ]
        return components.url
    }

    func resetToDefault() {
        serverHost = Self.defaultHost
        serverPort = Self.defaultPort
    }
}
