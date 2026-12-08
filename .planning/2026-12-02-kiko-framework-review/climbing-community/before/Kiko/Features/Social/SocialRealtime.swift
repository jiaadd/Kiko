import Foundation

enum SocialEventKind: String, CaseIterable, Hashable {
    case messages, notifications, social, community, wallet, profile
}

/// Recipient-only invalidations. Business objects are always fetched through the verified API.
@MainActor
final class SocialRealtime {
    private let configuration: AppConfiguration
    private let account: AccountStore
    private let userID: UUID
    private let session: URLSession
    private var connection: URLSessionWebSocketTask?
    private var runner: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var joinTimeout: Task<Void, Never>?
    private var generation = 0
    private var reference = 0
    private var active = false
    private var ended = false
    private var joined = false
    private var ready = false
    private var joinReference = ""
    private var heartbeatReference: String?
    private var subscriptionIDs: Set<Int> = []
    var onEvent: ((Set<SocialEventKind>) -> Void)?
    var onConnected: (() -> Void)?

    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.configuration = configuration; self.account = account; self.userID = userID
        let options = URLSessionConfiguration.ephemeral
        options.urlCache = nil; options.httpCookieStorage = nil; options.httpShouldSetCookies = false
        options.requestCachePolicy = .reloadIgnoringLocalCacheData
        options.timeoutIntervalForRequest = 20
        session = URLSession(configuration: options)
    }

    func setActive(_ value: Bool) {
        guard !ended, active != value else { return }
        active = value
        disconnect()
        guard value else { return }
        let epoch = generation
        runner = Task { [weak self] in
            guard let self else { return }
            var failures = 0
            while self.isCurrent(epoch) {
                do {
                    try await self.connect(epoch: epoch)
                    guard self.isCurrent(epoch) else { return }
                    try await self.receive(epoch: epoch)
                } catch {
                    guard self.isCurrent(epoch) else { return }
                }
                let wasReady = self.ready
                self.closeSocket()
                failures = wasReady ? 0 : min(failures + 1, 5)
                let delay = min(30, 1 << failures)
                do { try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000) }
                catch { return }
            }
        }
    }

    func end() {
        guard !ended else { return }
        ended = true; active = false; disconnect()
        onEvent = nil; onConnected = nil
        session.invalidateAndCancel()
    }

    private var topic: String { "realtime:kiko-social-" + userID.uuidString.lowercased() }
    private func isCurrent(_ epoch: Int) -> Bool { !ended && active && epoch == generation && !Task.isCancelled }
    private func nextReference() -> String { reference += 1; return String(reference) }

    private func disconnect() {
        generation += 1; runner?.cancel(); runner = nil; closeSocket()
    }
    private func closeSocket() {
        heartbeat?.cancel(); heartbeat = nil; joinTimeout?.cancel(); joinTimeout = nil
        connection?.cancel(with: .goingAway, reason: nil); connection = nil
        joined = false; ready = false; heartbeatReference = nil; subscriptionIDs = []
    }

    private func connect(epoch: Int) async throws {
        guard var url = URLComponents(url: configuration.supabaseURL, resolvingAgainstBaseURL: false) else { throw AccountError.invalidResponse }
        url.scheme = "wss"; url.path = "/realtime/v1/websocket"
        url.queryItems = [URLQueryItem(name: "apikey", value: configuration.publicAPIKey), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let endpoint = url.url else { throw AccountError.invalidResponse }
        try await account.authorized { token in
            guard self.isCurrent(epoch) else { throw CancellationError() }
            let socket = self.session.webSocketTask(with: endpoint)
            self.connection = socket; socket.maximumMessageSize = 64 * 1024; socket.resume()
            self.joinReference = self.nextReference()
            try await self.send(socket, event: "phx_join", ref: self.joinReference, payload: [
                "config": ["broadcast": ["ack": false, "self": false], "presence": ["enabled": false], "private": false,
                           "postgres_changes": [["event": "INSERT", "schema": "public", "table": "social_events", "filter": "user_id=eq." + self.userID.uuidString.lowercased()]]],
                "access_token": token
            ])
        }
        guard isCurrent(epoch), let socket = connection else { throw CancellationError() }
        joinTimeout = Task { [weak self, weak socket] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            guard let self, self.isCurrent(epoch), self.connection === socket, !self.ready else { return }
            socket?.cancel(with: .goingAway, reason: nil)
        }
        heartbeat = Task { [weak self, weak socket] in
            guard let self, let socket else { return }
            while self.isCurrent(epoch), self.connection === socket {
                do {
                    try await Task.sleep(nanoseconds: 20_000_000_000)
                    guard self.isCurrent(epoch), self.connection === socket else { return }
                    // Missing heartbeat replies close a half-open socket instead of waiting forever.
                    guard self.heartbeatReference == nil else { throw AccountError.invalidResponse }
                    try await self.account.authorized { token in
                        guard self.isCurrent(epoch), self.connection === socket else { throw CancellationError() }
                        try await self.send(socket, event: "access_token", ref: self.nextReference(), payload: ["access_token": token])
                    }
                    guard self.isCurrent(epoch), self.connection === socket else { return }
                    let ref = self.nextReference(); self.heartbeatReference = ref
                    try await self.send(socket, event: "heartbeat", ref: ref, payload: [:], phoenix: true)
                } catch {
                    guard self.isCurrent(epoch), self.connection === socket else { return }
                    socket.cancel(with: .goingAway, reason: nil); return
                }
            }
        }
    }

    private func send(_ socket: URLSessionWebSocketTask, event: String, ref: String, payload: [String: Any], phoenix: Bool = false) async throws {
        let envelope: [String: Any] = ["topic": phoenix ? "phoenix" : topic, "event": event, "payload": payload,
                                       "ref": ref, "join_ref": phoenix ? NSNull() : joinReference]
        let data = try JSONSerialization.data(withJSONObject: envelope)
        guard let text = String(data: data, encoding: .utf8) else { throw AccountError.invalidResponse }
        try await socket.send(.string(text))
    }

    private func receive(epoch: Int) async throws {
        guard let socket = connection else { throw AccountError.invalidResponse }
        while isCurrent(epoch), connection === socket {
            let incoming = try await socket.receive()
            guard isCurrent(epoch), connection === socket else { return }
            let data: Data
            switch incoming { case .data(let bytes): data = bytes; case .string(let text): data = Data(text.utf8); @unknown default: continue }
            guard data.count <= 64 * 1024,
                  let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let event = message["event"] as? String, let payload = message["payload"] as? [String: Any] else { continue }
            let receivedTopic = message["topic"] as? String
            let ref = message["ref"] as? String
            if event == "phx_reply", receivedTopic == "phoenix", ref == heartbeatReference {
                guard payload["status"] as? String == "ok" else { throw AccountError.invalidResponse }
                heartbeatReference = nil; continue
            }
            guard receivedTopic == topic else { continue }
            if event == "phx_reply", ref == joinReference {
                guard payload["status"] as? String == "ok", let response = payload["response"] as? [String: Any],
                      let changes = response["postgres_changes"] as? [[String: Any]] else { throw AccountError.invalidResponse }
                subscriptionIDs = Set(changes.compactMap { row in
                    guard row["event"] as? String == "INSERT", row["schema"] as? String == "public", row["table"] as? String == "social_events" else { return nil }
                    return row["id"] as? Int
                })
                guard !subscriptionIDs.isEmpty else { throw AccountError.invalidResponse }
                joined = true
            } else if event == "system" {
                let status = payload["status"] as? String
                if status == "error" || status == "timeout" { throw AccountError.invalidResponse }
                if joined, status == "ok", payload["extension"] as? String == "postgres_changes", !ready {
                    ready = true; joinTimeout?.cancel(); joinTimeout = nil; onConnected?()
                }
            } else if event == "postgres_changes", joined {
                guard let ids = payload["ids"] as? [Int], !Set(ids).isDisjoint(with: subscriptionIDs) else { throw AccountError.invalidResponse }
                if let kind = Self.eventKind(payload: payload, userID: userID) { onEvent?([kind]) }
            } else if event == "phx_error" || event == "phx_close" { throw AccountError.invalidResponse }
        }
    }

    /// No business data from the socket is accepted, even if an unexpected envelope is received.
    static func eventKind(payload: [String: Any], userID: UUID) -> SocialEventKind? {
        guard let change = payload["data"] as? [String: Any], change["type"] as? String == "INSERT",
              change["schema"] as? String == "public", change["table"] as? String == "social_events",
              let record = change["record"] as? [String: Any],
              let recipient = record["user_id"] as? String, UUID(uuidString: recipient) == userID,
              let kind = record["kind"] as? String else { return nil }
        return SocialEventKind(rawValue: kind)
    }
}
