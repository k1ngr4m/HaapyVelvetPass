import Foundation

final class RoomWebSocketClient: NSObject {
    enum Event {
        case connected
        case message(Data)
        case disconnected(Error?)
    }

    var onEvent: ((Event) -> Void)?

    private let lock = NSLock()
    private var urlSession: URLSession?
    private var task: URLSessionWebSocketTask?
    private var heartbeatTimer: Timer?
    private var isManuallyClosed = false
    private var connectionID: UInt64 = 0

    func connect(url: URL) {
        disconnect()

        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        let wsTask = session.webSocketTask(with: url)

        lock.lock()
        isManuallyClosed = false
        connectionID &+= 1
        let activeID = connectionID
        urlSession = session
        task = wsTask
        lock.unlock()

        wsTask.resume()
        receiveNext(for: wsTask, connectionID: activeID)
        startHeartbeat()
    }

    func disconnect() {
        lock.lock()
        isManuallyClosed = true
        connectionID &+= 1
        let oldTask = task
        let oldSession = urlSession
        task = nil
        urlSession = nil
        lock.unlock()

        stopHeartbeat()
        oldTask?.cancel(with: .normalClosure, reason: nil)
        oldSession?.invalidateAndCancel()
    }

    func send<P: Codable>(type: String, payload: P?) {
        let envelope = WireEnvelope(type: type, payload: payload)
        guard let data = try? JSONEncoder().encode(envelope),
              let text = String(data: data, encoding: .utf8) else { return }
        lock.lock()
        let activeTask = task
        lock.unlock()
        activeTask?.send(.string(text)) { _ in }
    }

    private func isCurrent(task wsTask: URLSessionWebSocketTask, connectionID id: UInt64? = nil) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isManuallyClosed, self.task === wsTask else { return false }
        if let id, self.connectionID != id { return false }
        return true
    }

    private func receiveNext(for wsTask: URLSessionWebSocketTask, connectionID: UInt64) {
        wsTask.receive { [weak self] result in
            guard let self, self.isCurrent(task: wsTask, connectionID: connectionID) else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    if let data = text.data(using: .utf8) {
                        DispatchQueue.main.async {
                            guard self.isCurrent(task: wsTask, connectionID: connectionID) else { return }
                            self.onEvent?(.message(data))
                        }
                    }
                case .data(let data):
                    DispatchQueue.main.async {
                        guard self.isCurrent(task: wsTask, connectionID: connectionID) else { return }
                        self.onEvent?(.message(data))
                    }
                @unknown default:
                    break
                }
                self.receiveNext(for: wsTask, connectionID: connectionID)

            case .failure(let error):
                self.stopHeartbeat()
                DispatchQueue.main.async {
                    guard self.isCurrent(task: wsTask, connectionID: connectionID) else { return }
                    self.onEvent?(.disconnected(error))
                }
            }
        }
    }

    private func startHeartbeat() {
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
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
        guard isCurrent(task: webSocketTask) else { return }
        DispatchQueue.main.async {
            guard self.isCurrent(task: webSocketTask) else { return }
            self.onEvent?(.connected)
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        guard isCurrent(task: webSocketTask) else { return }
        stopHeartbeat()
        DispatchQueue.main.async {
            guard self.isCurrent(task: webSocketTask) else { return }
            self.onEvent?(.disconnected(nil))
        }
    }
}
