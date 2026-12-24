import Foundation
import Combine

enum ConnectionStatus: Equatable {
    case idle
    case connecting
    case connected
    case reconnecting
    case failed(String)
}

@MainActor
final class RoomSessionStore: ObservableObject {
    @Published private(set) var roomState: RoomState?
    @Published private(set) var rawGameState: Data?
    @Published private(set) var connectionStatus: ConnectionStatus = .idle
    @Published var toastError: String?
    @Published private(set) var serverOnline: Bool?
    @Published private(set) var serverActiveRooms: Int = 0
    @Published private(set) var serverVersion: String?

    let config: AppConfig
    private let api: RoomAPIClient
    private let ws: RoomWebSocketClient
    private var activeRoomCode: String?
    private var activeProfile: PlayerProfile?

    init(config: AppConfig) {
        self.config = config
        self.api = RoomAPIClient(config: config)
        self.ws = RoomWebSocketClient()
        self.ws.onEvent = { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleWebSocketEvent(event)
            }
        }
    }

    // MARK: - Server Health

    func refreshServerHealth() async {
        do {
            let health = try await api.fetchHealth()
            serverOnline = (health.status == "ok")
            serverActiveRooms = health.activeRooms
            serverVersion = health.version
        } catch {
            serverOnline = false
            serverVersion = nil
        }
    }

    // MARK: - Room Lifecycle

    func createAndJoinRoom(
        gameId: String,
        profile: PlayerProfile,
        maxPlayers: Int? = nil
    ) async -> Bool {
        await createAndJoinRoom(
            gameId: gameId,
            profile: profile,
            maxPlayers: maxPlayers,
            gameConfig: Optional<EmptyPayload>.none
        )
    }

    func createAndJoinRoom<C: Codable>(
        gameId: String,
        profile: PlayerProfile,
        maxPlayers: Int? = nil,
        gameConfig: C?
    ) async -> Bool {
        toastError = nil
        connectionStatus = .connecting
        do {
            let created = try await api.createRoom(
                gameId: gameId,
                profile: profile,
                maxPlayers: maxPlayers,
                gameConfig: gameConfig
            )
            connectToRoom(code: created.roomCode, profile: profile)
            return true
        } catch {
            connectionStatus = .failed(error.localizedDescription)
            toastError = error.localizedDescription
            VPHaptics.error()
            return false
        }
    }

    func joinRoom(code: String, profile: PlayerProfile) async -> Bool {
        let normalized = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard normalized.count == 6 else {
            toastError = "请输入完整的 6 位房间号"
            VPHaptics.warning()
            return false
        }

        toastError = nil
        connectionStatus = .connecting
        do {
            _ = try await api.fetchRoomSummary(code: normalized)
            connectToRoom(code: normalized, profile: profile)
            return true
        } catch {
            connectionStatus = .failed(error.localizedDescription)
            toastError = error.localizedDescription
            VPHaptics.error()
            return false
        }
    }

    func leaveRoom() {
        ws.disconnect()
        activeRoomCode = nil
        activeProfile = nil
        roomState = nil
        rawGameState = nil
        connectionStatus = .idle
    }

    func reconnectIfNeeded() {
        guard let code = activeRoomCode, let profile = activeProfile else { return }
        switch connectionStatus {
        case .connected, .connecting, .reconnecting:
            return
        case .idle, .failed:
            connectionStatus = .reconnecting
            Task { [weak self] in
                guard let self else { return }
                do {
                    _ = try await self.api.fetchRoomSummary(code: code)
                    guard self.activeRoomCode == code else { return }
                    self.connectToRoom(code: code, profile: profile)
                } catch let apiErr as RoomAPIError where apiErr.isNotFound {
                    guard self.activeRoomCode == code else { return }
                    self.leaveRoom()
                    self.toastError = "房间已关闭（可能因服务端重启或超时）"
                    VPHaptics.warning()
                } catch {
                    guard self.activeRoomCode == code else { return }
                    self.connectionStatus = .failed(error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Room Commands

    func setReady(_ ready: Bool) {
        ws.send(type: RoomMessageType.playerReady, payload: PlayerReadyPayload(ready: ready))
    }

    func kickPlayer(id: String) {
        ws.send(type: RoomMessageType.playerKick, payload: PlayerKickPayload(targetPlayerId: id))
    }

    func addBots(count: Int = 0) {
        ws.send(type: RoomMessageType.botAdd, payload: BotAddPayload(count: count))
    }

    func removeBot(id: String? = nil) {
        ws.send(type: RoomMessageType.botRemove, payload: BotRemovePayload(botId: id))
    }

    func selectGame(id: String) {
        ws.send(type: RoomMessageType.gameSelect, payload: GameSelectPayload(gameId: id))
    }

    func updateRoomConfig<C: Codable>(maxPlayers: Int? = nil, gameConfig: C) {
        ws.send(
            type: RoomMessageType.roomConfig,
            payload: RoomConfigPayload(maxPlayers: maxPlayers, gameConfig: gameConfig)
        )
    }

    func startGame(allowPreviewMode: Bool = false) {
        ws.send(
            type: RoomMessageType.gameStart,
            payload: GameStartPayload<EmptyPayload>(allowPreviewMode: allowPreviewMode, config: nil)
        )
    }

    func startGame<C: Codable>(config: C, allowPreviewMode: Bool = false) {
        ws.send(
            type: RoomMessageType.gameStart,
            payload: GameStartPayload(allowPreviewMode: allowPreviewMode, config: config)
        )
    }

    func returnToLobby() {
        ws.send(type: RoomMessageType.gameReturnLobby, payload: Optional<EmptyPayload>.none)
    }

    func sendGameAction(_ action: String) {
        ws.send(
            type: RoomMessageType.gameAction,
            payload: GameActionPayload<EmptyPayload>(action: action, data: nil)
        )
    }

    func sendGameAction<D: Codable>(_ action: String, data: D) {
        ws.send(
            type: RoomMessageType.gameAction,
            payload: GameActionPayload(action: action, data: data)
        )
    }

    // MARK: - Helpers

    func currentPlayer(for profileId: String) -> RoomPlayer? {
        roomState?.players.first(where: { $0.id == profileId })
    }

    func isHost(profileId: String) -> Bool {
        roomState?.hostId == profileId
    }

    // MARK: - Internal

    private func connectToRoom(code: String, profile: PlayerProfile) {
        guard let url = config.webSocketURL(roomCode: code, profile: profile) else {
            connectionStatus = .failed("无法构造连接地址")
            return
        }
        activeRoomCode = code
        activeProfile = profile
        ws.connect(url: url)
    }

    private func handleWebSocketEvent(_ event: RoomWebSocketClient.Event) {
        switch event {
        case .connected:
            connectionStatus = .connected
            VPHaptics.success()

        case .message(let data):
            decodeIncomingMessage(data)

        case .disconnected(let error):
            if activeRoomCode != nil {
                connectionStatus = .failed(error?.localizedDescription ?? "与房间的连接已断开")
            } else {
                connectionStatus = .idle
            }
        }
    }

    private func decodeIncomingMessage(_ data: Data) {
        guard let env = try? JSONDecoder().decode(RawEnvelope.self, from: data) else { return }

        switch env.type {
        case RoomMessageType.roomState:
            if let payloadData = env.payload?.data,
               let state = try? JSONDecoder().decode(RoomState.self, from: payloadData) {
                self.roomState = state
                if !state.isPlaying {
                    self.rawGameState = nil
                }
            }

        case RoomMessageType.gameState:
            self.rawGameState = env.payload?.data

        case RoomMessageType.error:
            if let payloadData = env.payload?.data,
               let err = try? JSONDecoder().decode(ServerErrorPayload.self, from: payloadData) {
                self.toastError = err.message
                VPHaptics.error()
                if err.code == "kicked" || err.code == "join_failed" {
                    leaveRoom()
                }
            }

        case RoomMessageType.roomClosed:
            if let payloadData = env.payload?.data,
               let closed = try? JSONDecoder().decode(RoomClosedPayload.self, from: payloadData) {
                switch closed.reason {
                case "idle_timeout":
                    toastError = "房间长时间无人活动已自动解散"
                case "server_shutdown":
                    toastError = "服务端重启维护，房间已关闭"
                default:
                    toastError = "房间已解散"
                }
            } else {
                toastError = "房间已解散"
            }
            leaveRoom()

        default:
            break
        }
    }
}
