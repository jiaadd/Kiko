import UIKit

/// A single UUID-only intent survives restore/first login for at most sixty seconds.
@MainActor
final class PushNavigation {
    private var userID: UUID?
    private var generation = UUID()
    private var pending: (event: UUID, received: Date, id: UUID)?
    private var resolving: UUID?
    private let resolve: (UUID) async throws -> PushTarget
    private let route: (PushTarget, @escaping () -> Bool) async throws -> Void
    private let safe: () -> Bool
    private let unavailable: () -> Void
    private let blocked: () -> Void
    private let now: () -> Date
    init(resolve: @escaping (UUID) async throws -> PushTarget, route: @escaping (PushTarget, @escaping () -> Bool) async throws -> Void, safe: @escaping () -> Bool, unavailable: @escaping () -> Void, blocked: @escaping () -> Void = {}, now: @escaping () -> Date = Date.init) {
        self.resolve = resolve; self.route = route; self.safe = safe; self.unavailable = unavailable; self.blocked = blocked; self.now = now
    }
    /// The production tab entry delegates here; all pushes use the existing guarded routers.
    static func route(_ target: PushTarget, navigation: UINavigationController, router: SocialRouter,
                      conversation: (UUID) async throws -> SocialConversation, allowRoute: @escaping () -> Bool) async throws {
        guard allowRoute(), let source = navigation.topViewController else { throw AccountError.superseded }
        switch target.kind {
        case .conversation:
            let value = try await conversation(target.targetID)
            guard allowRoute(), navigation.topViewController === source, value.canOpenHistory else { throw AccountError.superseded }
            router.showChat(value, from: source)
        case .profile: router.showProfile(target.targetID, from: source)
        case .video: router.showVideo(target.targetID, from: source)
        }
    }
    func attach(_ id: UUID?) {
        guard id != userID else { return }
        if userID != nil { clear() }
        userID = id; generation = UUID()
    }
    func clear() { pending = nil; resolving = nil; generation = UUID() }
    func receive(_ event: UUID, receivedAt: Date? = nil) {
        if pending?.event == event, resolving != nil { return }
        pending = (event, receivedAt ?? now(), UUID()); generation = UUID()
    }
    func openPending() async {
        guard let intent = pending else { return }
        guard now().timeIntervalSince(intent.received) < 60 else { clear(); return }
        guard let userID else { return }
        guard safe() else { clear(); blocked(); return }
        guard resolving != intent.id else { return }
        resolving = intent.id
        defer { if resolving == intent.id { resolving = nil } }
        let gen = generation
        func current() -> Bool { self.generation == gen && self.userID == userID && self.pending?.id == intent.id && self.now().timeIntervalSince(intent.received) < 60 && !Task.isCancelled }
        do {
            let target = try await resolve(intent.event)
            guard current() else { return }
            guard safe() else { clear(); blocked(); return }
            try await route(target, { current() && self.safe() })
            guard current() else { return }; clear()
        } catch {
            guard current() else { return }; clear()
            if safe() { unavailable() }
        }
    }
}

/// Carries no event/target. Observe only while a neutral notice is waiting for a safe root.
/// Polling avoids taking ownership of presentation/navigation delegates or draft screens.
@MainActor
final class PushNeutralNotice {
    private let safe: () -> Bool
    private let show: () -> Void
    private let observe: (@escaping () -> Void) -> (() -> Void)
    private var pending = false
    private var cancelObservation: (() -> Void)?

    init(safe: @escaping () -> Bool, show: @escaping () -> Void,
         observe: ((@escaping () -> Void) -> (() -> Void))? = nil) {
        self.safe = safe; self.show = show
        self.observe = observe ?? { tick in PushNeutralNotice.observeSafety(tick) }
    }
    func request() {
        guard !pending else { return }
        pending = true
        if safe() { drain(); return }
        cancelObservation = observe { [weak self] in self?.drain() }
    }
    func drain() {
        guard pending, safe() else { return }
        clear() // Consume before presentation so reentrant ticks cannot duplicate the alert.
        show()
    }
    func clear() {
        pending = false
        cancelObservation?(); cancelObservation = nil
    }
    deinit { cancelObservation?() }

    private static func observeSafety(_ tick: @escaping () -> Void) -> (() -> Void) {
        let timer = Timer(timeInterval: 0.2, repeats: true) { _ in
            Task { @MainActor in tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        return { timer.invalidate() }
    }
}
