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

/// Holds fixed server endpoint configuration.
final class AppConfig: ObservableObject {
    static let defaultHost = "49.235.23.27"
    static let defaultPort = 18421

    let serverHost: String = AppConfig.defaultHost
    let serverPort: Int = AppConfig.defaultPort

    var httpBaseURL: URL {
        var components = URLComponents()
        components.scheme = "http"
        components.host = serverHost
        components.port = serverPort
        if let url = components.url {
            return url
        }
        return URL(string: "http://\(Self.defaultHost):\(Self.defaultPort)")!
    }

    func webSocketURL(roomCode: String, profile: PlayerProfile) -> URL? {
        var components = URLComponents()
        components.scheme = "ws"
        components.host = serverHost
        components.port = serverPort
        components.path = "/ws"
        var items = [
            URLQueryItem(name: "room", value: roomCode),
            URLQueryItem(name: "playerId", value: profile.id),
            URLQueryItem(name: "name", value: profile.nickname),
            URLQueryItem(name: "avatar", value: profile.avatarId)
        ]
        if !profile.sessionToken.isEmpty {
            items.append(URLQueryItem(name: "token", value: profile.sessionToken))
        }
        components.queryItems = items
        return components.url
    }
}
