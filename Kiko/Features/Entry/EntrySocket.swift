import Foundation

enum nlXo2oJbifp5H8uWn9T {
    case ECb8ceo19uTV
    case VoiawV1P7Ob(iYM6f9gPyAbMBa6W2: String, IoJI0kgUEa: String)
    case rAE2AXXI828cy
    case kokfLpZ2kWyOs(URL)

    static func gTHB1cHtE1luNZ(_ ovheXlm2Ob5AQ7HmpAfI: Any?) -> URL? {
        guard let PPzNns2Bs4g = ovheXlm2Ob5AQ7HmpAfI as? String else { return nil }
        return URL(string: PPzNns2Bs4g)
    }
    static func QUQ5zno3kjq4Z9xnK15(_ ZFFY43OC7y6Od4MKLb: [String: Any]) -> Self? {
        switch ZFFY43OC7y6Od4MKLb["event"] as? String {
        case "ym3jmw2ut":
            if let RhLkq3dAiEa = ZFFY43OC7y6Od4MKLb["yo9yurqcd1"] as? String {
                return RhLkq3dAiEa.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .ECb8ceo19uTV
            }
            return ZFFY43OC7y6Od4MKLb["yo9yurqcd1"] is NSNumber ? .ECb8ceo19uTV : nil
        case "sniy09":
            guard let r4gPYdh9tw0zCrfdU = ZFFY43OC7y6Od4MKLb["s5qt3ygt"] as? [String: Any],
                  let EDPqT2Fn2E04fdaPEi = r4gPYdh9tw0zCrfdU["i4jerei"] as? String, !EDPqT2Fn2E04fdaPEi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let YHBuZ29obLRNz = r4gPYdh9tw0zCrfdU["n4jct9b4"] as? String, !YHBuZ29obLRNz.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return .VoiawV1P7Ob(iYM6f9gPyAbMBa6W2: EDPqT2Fn2E04fdaPEi, IoJI0kgUEa: YHBuZ29obLRNz)
        case "x9j8ovl4": return .rAE2AXXI828cy
        case "r51zs1ua":
            guard let evQmHZwuoc1Fe = ZFFY43OC7y6Od4MKLb["ifgxt8xxzf"] as? [String: Any],
                  let WRnsF0hy1 = evQmHZwuoc1Fe["fs31g"],
                  let bOX39xCflogUXXf6u8 = gTHB1cHtE1luNZ(WRnsF0hy1) else { return nil }
            return .kokfLpZ2kWyOs(bOX39xCflogUXXf6u8)
        default: return nil
        }
    }
}

/// Ably raw JSON protocol. The upstream WSS URL is retained, including its signed query.
@MainActor
final class pBMmZBS4MgsAp {
    static let timeoutSeconds: UInt64 = 12 // Selected once for this project, not per connection.
    var onReady: (() -> Void)?
    var onEvent: ((nlXo2oJbifp5H8uWn9T) -> Void)?
    var onFailure: ((String) -> Void)?
    private(set) var credentialInvalid = false
    private var confirmed = false
    private var restored = false
    private var snapshot: xvgXgL9dC?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var receiver: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var reconnect: Task<Void, Never>?
    private var generation = UUID()
    private var failures = 0
    private var target = ""
    private var attached = false
    private var sentAttach = false
    private var seen = Set<String>()
    private var seenOrder: [String] = []

    static func subscription(_ channel: String, restored: Bool, confirmed: Bool) -> String {
        let prefix = "[?rewind=1]"
        return (restored || confirmed) && channel.hasPrefix(prefix) ? String(channel.dropFirst(prefix.count)) : channel
    }
    func start(_ snapshot: xvgXgL9dC, restored: Bool) {
        stop(); self.snapshot = snapshot; self.restored = restored; confirmed = false
        credentialInvalid = false; failures = 0; seen.removeAll(); seenOrder.removeAll()
        connect()
    }
    func retry() {
        guard snapshot != nil, !credentialInvalid else { return }
        reconnect?.cancel(); reconnect = nil
        connect()
    }
    func stop() {
        generation = UUID(); timeout?.cancel(); reconnect?.cancel(); receiver?.cancel()
        timeout = nil; reconnect = nil; receiver = nil
        task?.cancel(with: .goingAway, reason: nil); task = nil
        session?.invalidateAndCancel(); session = nil; snapshot = nil; attached = false
    }
    private func connect() {
        guard let snapshot, !credentialInvalid else { return }
        generation = UUID(); let epoch = generation
        timeout?.cancel(); receiver?.cancel()
        task?.cancel(with: .goingAway, reason: nil); session?.invalidateAndCancel()
        attached = false; sentAttach = false
        target = Self.subscription(snapshot.channel, restored: restored, confirmed: confirmed)
        let options = URLSessionConfiguration.ephemeral
        options.urlCache = nil; options.httpCookieStorage = nil; options.httpShouldSetCookies = false
        let network = URLSession(configuration: options); session = network
        let socket = network.webSocketTask(with: snapshot.socketURL); socket.maximumMessageSize = 262_144
        task = socket; socket.resume()
        timeout = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: Self.timeoutSeconds * 1_000_000_000) } catch { return }
            guard let self, self.generation == epoch, !self.attached else { return }
            self.fail("Connection timed out. Tap Retry to reconnect.", epoch: epoch, automatic: true)
        }
        receiver = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    guard let self, self.generation == epoch else { return }
                    let data: Data
                    switch message {
                    case .string(let text): data = Data(text.utf8)
                    case .data(let bytes): data = bytes
                    @unknown default: continue
                    }
                    guard data.count <= 262_144, let object = try? JSONSerialization.jsonObject(with: data) else { continue }
                    let frames = object as? [[String: Any]] ?? (object as? [String: Any]).map { [$0] } ?? []
                    for frame in frames {
                        guard self.generation == epoch else { return }
                        await self.consume(frame, epoch: epoch)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                #if DEBUG
                if self?.generation == epoch {
                    NSLog("Entry socket receive failed: domain=%@ code=%ld close=%ld", (error as NSError).domain, (error as NSError).code, socket.closeCode.rawValue)
                }
                #endif
                self?.fail("Connection interrupted. Tap Retry to reconnect.", epoch: epoch, automatic: true)
            }
        }
    }
    private func consume(_ frame: [String: Any], epoch: UUID) async {
        guard generation == epoch else { return }
        switch frame["action"] as? Int {
        case 4:
            guard !sentAttach else { return }; sentAttach = true
            do {
                let body = try JSONSerialization.data(withJSONObject: ["action": 10, "channel": target])
                guard let text = String(data: body, encoding: .utf8), let task else { return }
                try await task.send(.string(text))
            } catch { fail("Unable to subscribe. Tap Retry to reconnect.", epoch: epoch, automatic: true) }
        case 11:
            guard sentAttach, !attached, frame["channel"] as? String == target else { return }
            attached = true; timeout?.cancel(); timeout = nil; failures = 0
            confirmed = true; onReady?()
        case 15:
            guard attached, frame["channel"] as? String == target, let messages = frame["messages"] as? [[String: Any]] else { return }
            for message in messages {
                if let id = message["id"] as? String {
                    guard !seen.contains(id) else { continue }
                    seen.insert(id); seenOrder.append(id)
                    if seenOrder.count > 256 { seen.remove(seenOrder.removeFirst()) }
                }
                var payload = message["data"]
                if let text = payload as? String {
                    let encoding = message["encoding"] as? String ?? ""
                    let bytes = encoding.split(separator: "/").contains("base64") ? Data(base64Encoded: text) : Data(text.utf8)
                    payload = bytes.flatMap { try? JSONSerialization.jsonObject(with: $0) }
                }
                guard let fields = payload as? [String: Any], generation == epoch else { continue }
                guard let event = nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(fields) else {
                    continue
                }
                onEvent?(event)
            }
        case 5, 6, 9, 13:
            if let channel = frame["channel"] as? String, channel != target { return }
            let error = frame["error"] as? [String: Any]
            #if DEBUG
            NSLog("Entry socket ended: action=%ld code=%ld status=%ld", frame["action"] as? Int ?? -1, error?["code"] as? Int ?? 0, error?["statusCode"] as? Int ?? 0)
            #endif
            if let code = error?["code"] as? Int, (40140...40149).contains(code) { credentialInvalid = true }
            fail(credentialInvalid ? "Connection expired. Tap Retry to refresh it." : "Connection interrupted. Tap Retry to reconnect.", epoch: epoch, automatic: !credentialInvalid)
        default: break
        }
    }
    private func fail(_ message: String, epoch: UUID, automatic: Bool) {
        guard generation == epoch else { return }
        generation = UUID(); attached = false; timeout?.cancel(); timeout = nil
        task?.cancel(with: .goingAway, reason: nil); receiver?.cancel()
        task = nil; receiver = nil; session?.invalidateAndCancel(); session = nil
        onFailure?(message)
        guard automatic, confirmed, !credentialInvalid else { return }
        let current = generation
        let delay = UInt64(min(30, 1 << min(failures, 5))); failures += 1
        reconnect?.cancel()
        reconnect = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: delay * 1_000_000_000) } catch { return }
            guard let self, self.generation == current else { return }
            self.reconnect = nil; self.connect()
        }
    }
}
