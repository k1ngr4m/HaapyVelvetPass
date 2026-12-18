import Foundation

final class RoomWebSocketClient: NSObject {
    enum Event {
        case connected
        case message(Data)
        case disconnected(Error?)
    }

    var onEvent: ((Event) -> Void)?

    private var urlSession: URLSession?
    private var task: URLSessionWebSocketTask?
    private var heartbeatTimer: Timer?
    private var isManuallyClosed = false

    func connect(url: URL) {
        disconnect()
        isManuallyClosed = false

        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        self.urlSession = session
        let wsTask = session.webSocketTask(with: url)
        self.task = wsTask
        wsTask.resume()
        receiveNext()
        startHeartbeat()
    }

    func disconnect() {
        isManuallyClosed = true
        stopHeartbeat()
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
    }

    func send<P: Codable>(type: String, payload: P?) {
        let envelope = WireEnvelope(type: type, payload: payload)
        guard let data = try? JSONEncoder().encode(envelope),
              let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { _ in }
    }

    private func receiveNext() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    if let data = text.data(using: .utf8) {
                        DispatchQueue.main.async {
                            self.onEvent?(.message(data))
                        }
                    }
                case .data(let data):
                    DispatchQueue.main.async {
                        self.onEvent?(.message(data))
                    }
                @unknown default:
                    break
                }
                self.receiveNext()

            case .failure(let error):
                self.stopHeartbeat()
                if !self.isManuallyClosed {
                    DispatchQueue.main.async {
                        self.onEvent?(.disconnected(error))
                    }
                }
            }
        }
    }

    private func startHeartbeat() {
        DispatchQueue.main.async {
            self.stopHeartbeat()
            self.heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
                self?.send(type: RoomMessageType.ping, payload: Optional<EmptyPayload>.none)
            }
        }
    }

    private func stopHeartbeat() {
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
        }
    }
}

extension RoomWebSocketClient: URLSessionWebSocketDelegate {
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        DispatchQueue.main.async {
            self.onEvent?(.connected)
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        stopHeartbeat()
        if !isManuallyClosed {
            DispatchQueue.main.async {
                self.onEvent?(.disconnected(nil))
            }
        }
    }
}
