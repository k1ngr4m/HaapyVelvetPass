import Foundation
import Combine

/// Exposes semantic version and build number sourced from Info.plist (MARKETING_VERSION / CURRENT_PROJECT_VERSION).
enum AppVersion {
    static let fallbackMarketingVersion = "0.1.0"
    static let fallbackBuildNumber = "1"

    static func marketingVersion(in bundle: Bundle = .main) -> String {
        if let raw = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !raw.isEmpty,
           !raw.hasPrefix("$(") {
            return raw
        }
        return fallbackMarketingVersion
    }

    static func buildNumber(in bundle: Bundle = .main) -> String {
        if let raw = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           !raw.isEmpty,
           !raw.hasPrefix("$(") {
            return raw
        }
        return fallbackBuildNumber
    }

    static func displayString(in bundle: Bundle = .main) -> String {
        "v\(marketingVersion(in: bundle)) (\(buildNumber(in: bundle)))"
    }

    static var current: String {
        marketingVersion()
    }

    static var build: String {
        buildNumber()
    }

    static var fullDisplay: String {
        displayString()
    }
}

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
