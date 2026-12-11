import Foundation

/// Main actor owns UI-visible identity and the generation across every suspension.
@MainActor
final class AccountStore {
    enum State: Equatable {
        case restoring
        case signedOut
        case signedIn(Profile)
        case entryAuthenticated(userID: UUID)
        // No Profile required. nil receipt means the actual status session ended, never acceptance.
        case deletionRecovery(userID: UUID, receipt: AccountDeletionReceipt?)
        case unavailable(String)
    }

    private let api: AccountServing
    private let storage: CredentialStoring
    private let usesLocalEntry: Bool
    var requiresSignIn: Bool { storage.requiresSignIn }
    private var credentials: SessionCredentials?
    private(set) var entryIsRestore = true
    var entryIdentity: ScinXhLy5RmI? {
        guard let credentials else { return nil }
        return ScinXhLy5RmI.read(token: credentials.accessToken, userID: credentials.userID)
    }
    var entryAuthenticatedUserID: UUID? {
        switch state {
        case .signedIn(let profile): return profile.id
        case .entryAuthenticated(let userID): return userID
        default: return nil
        }
    }
    // Transient root copy only; never a persisted deletion marker.
    private(set) var sessionEnded = false
    private var generation = 0
    private var refreshTask: (id: UUID, token: String, task: Task<TokenSession, Error>)?
    private var recovery: (link: RecoveryLink, user: AuthUser, receivedAt: Date)?
    private var recoveryID = UUID()
    private(set) var state: State = .restoring {
        didSet { if oldValue != state { onStateChange?(state) } }
    }
    var onStateChange: ((State) -> Void)?

    init(api: AccountServing, storage: CredentialStoring, usesLocalEntry: Bool = false) {
        self.api = api
        self.storage = storage
        self.usesLocalEntry = usesLocalEntry
    }

    func restore() async {
        #if DEBUG
        NSLog("Kiko entry milestone=session_restore_begin uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        defer { NSLog("Kiko entry milestone=session_restore_end uptime=%.3f", ProcessInfo.processInfo.systemUptime) }
        #endif
        entryIsRestore = true
        generation += 1
        let requestGeneration = generation
        refreshTask?.task.cancel()
        refreshTask = nil
        sessionEnded = false
        state = .restoring
        do {
            guard let saved = try storage.read() else { credentials = nil; state = .signedOut; return }
            credentials = saved
            let active = try await requestCredentials(generation: requestGeneration)
            try check(requestGeneration)
            if usesLocalEntry { try await loadEntryIdentity(userID: active.userID, generation: requestGeneration) }
            else { try await loadOwnProfile(userID: active.userID, generation: requestGeneration, verifyUser: true) }
        } catch {
            handleSessionFailure(error, generation: requestGeneration)
        }
    }

    /// One user action signs in, or registers only after a matching server-issued challenge.
    func continueWithEmail(_ input: LoginInput) async throws {
        entryIsRestore = false
        generation += 1
        let requestGeneration = generation
        if let challenge = try await login(input, generation: requestGeneration) {
            try check(requestGeneration)
            let registration = try RegistrationInput(email: challenge.email, password: input.password,
                                                     confirmation: input.password, ticket: challenge.token)
            try await register(registration, generation: requestGeneration)
        }
    }

    /// Returns the server challenge. Authenticated outcomes update the root state.
    func login(_ input: LoginInput) async throws -> RegistrationChallenge? {
        entryIsRestore = false
        generation += 1
        return try await login(input, generation: generation)
    }

    private func login(_ input: LoginInput, generation requestGeneration: Int) async throws -> RegistrationChallenge? {
        let result = try await api.login(input)
        try check(requestGeneration)
        switch result {
        case .registration(let challenge):
            guard challenge.email == input.email else { throw AccountError.invalidResponse }
            return challenge
        case .authenticated(let session):
            try await accept(session, generation: requestGeneration)
            return nil
        }
    }

    func register(_ input: RegistrationInput) async throws {
        entryIsRestore = false
        generation += 1
        try await register(input, generation: generation)
    }

    private func register(_ input: RegistrationInput, generation requestGeneration: Int) async throws {
        try check(requestGeneration)
        let session = try await api.register(input)
        try check(requestGeneration)
        try await accept(session, generation: requestGeneration)
    }

    func cancelPendingAuthentication() {
        generation += 1
        cancelRecovery()
    }

    func cancelRecovery() {
        recoveryID = UUID()
        recovery = nil
    }

    /// Token stays inside the request adapter; an old account's completion never reaches a new UI.
    func authorized<T>(_ operation: (String) async throws -> T) async throws -> T {
        let requestGeneration = generation
        do {
            let active = try await requestCredentials(generation: requestGeneration)
            let result: T
            do { result = try await operation(active.accessToken) }
            catch {
                try check(requestGeneration)
                guard let error = error as? AccountError, case .server(_, _, let status) = error, status == 401 else { throw error }
                let renewed = try await requestCredentials(generation: requestGeneration, rejectedToken: active.accessToken)
                result = try await operation(renewed.accessToken)
            }
            try check(requestGeneration)
            return result
        } catch {
            try check(requestGeneration)
            if (error as? AccountError) == .sessionExpired { handleSessionFailure(error, generation: requestGeneration) }
            throw error
        }
    }

    private func requestCredentials(generation value: Int, rejectedToken: String? = nil) async throws -> SessionCredentials {
        try check(value)
        guard let saved = credentials else { throw AccountError.sessionExpired }
        let needsRefresh = saved.expiresAt.timeIntervalSinceNow < 60 || rejectedToken == saved.accessToken
        guard needsRefresh else { return saved }
        let session = try await refresh(saved.refreshToken)
        try check(value)
        let active = try session.credentials()
        guard active.userID == saved.userID else { throw AccountError.invalidResponse }
        try storage.save(active)
        credentials = active
        return active
    }

    func reloadProfile() async {
        guard let saved = credentials else { await restore(); return }
        let requestGeneration = generation
        do {
            var active = saved
            if saved.expiresAt.timeIntervalSinceNow < 60 {
                let session = try await refresh(saved.refreshToken)
                try check(requestGeneration)
                active = try session.credentials()
                guard active.userID == saved.userID else { throw AccountError.invalidResponse }
                try storage.save(active)
                credentials = active
            }
            try await loadOwnProfile(userID: active.userID, generation: requestGeneration)
        } catch { handleSessionFailure(error, generation: requestGeneration) }
    }

    /// The local web route shares authentication, not the community profile service.
    func reloadEntryIdentity() async {
        guard usesLocalEntry, case .entryAuthenticated(let userID) = state else { return }
        let epoch = generation
        do { try await loadEntryIdentity(userID: userID, generation: epoch) }
        catch {
            // A temporary foreground network failure must not tear down a loaded web page.
            if (error as? AccountError) == .sessionExpired { handleSessionFailure(error, generation: epoch) }
        }
    }

    func loadEntryCommunityProfile() async {
        guard usesLocalEntry, case .entryAuthenticated(let userID) = state else { return }
        let epoch = generation
        do { try await loadOwnProfile(userID: userID, generation: epoch) }
        catch { handleSessionFailure(error, generation: epoch) }
    }

    /// Clear local identity before attempting remote revocation; offline logout remains possible.
    func signOut() throws {
        generation += 1
        refreshTask?.task.cancel()
        refreshTask = nil
        cancelRecovery()
        sessionEnded = false
        let oldToken = credentials?.accessToken
        credentials = nil
        do { try storage.clear() }
        catch { state = .unavailable("Your secure session couldn't be removed. Please try again."); throw error }
        state = .signedOut
        if let oldToken {
            let api = api
            Task { try? await api.logout(accessToken: oldToken) }
        }
    }

    func sendRecovery(email: String) async throws {
        let normalized = try LoginInput(email: email, password: "validation-only").email
        try await api.recover(email: normalized)
    }

    func prepareRecovery(url: URL) async throws {
        let link = try RecoveryLink(url: url)
        let requestGeneration = generation
        let requestID = UUID()
        recoveryID = requestID
        recovery = nil
        let user = try await api.user(accessToken: link.accessToken)
        try check(requestGeneration)
        guard recoveryID == requestID else { throw AccountError.superseded }
        recovery = (link, user, Date())
    }

    func setRecoveredPassword(_ password: String, confirmation: String) async throws {
        guard let pending = recovery, Date().timeIntervalSince(pending.receivedAt) < pending.link.expiresIn else {
            throw AccountError.validation("Your password reset link has expired. Request a new link.")
        }
        guard let email = pending.user.email else { throw AccountError.invalidResponse }
        _ = try RegistrationInput(email: email, password: password, confirmation: confirmation, ticket: "recovery")
        let requestGeneration = generation
        try await api.updatePassword(password, accessToken: pending.link.accessToken)
        try check(requestGeneration)
        // Password update is the commit point. No subsequent refresh/storage failure may undo its UI result.
        recovery = nil
        let api = api
        Task { try? await api.logout(accessToken: pending.link.accessToken) }
    }

    private func refresh(_ token: String) async throws -> TokenSession {
        if let current = refreshTask, current.token == token { return try await refreshResult(current.task) }
        refreshTask?.task.cancel()
        let id = UUID()
        let task = Task { try await api.refresh(token) }
        refreshTask = (id, token, task)
        // A cancelled earlier request must not erase a later refresh task after it resumes.
        defer { if refreshTask?.id == id { refreshTask = nil } }
        return try await refreshResult(task)
    }

    private func refreshResult(_ task: Task<TokenSession, Error>) async throws -> TokenSession {
        do { return try await task.value }
        catch {
            if (error as? AccountError)?.confirmedInvalidRefresh == true { throw AccountError.sessionExpired }
            throw error
        }
    }

    private func accept(_ session: TokenSession, generation requestGeneration: Int) async throws {
        try check(requestGeneration)
        let active = try session.credentials()
        // Persist only credentials, even if the subsequent profile fetch is temporarily unavailable.
        try storage.save(active)
        credentials = active
        do {
            if usesLocalEntry { try await loadEntryIdentity(userID: active.userID, generation: requestGeneration) }
            else { try await loadOwnProfile(userID: active.userID, generation: requestGeneration, verifyUser: true) }
        } catch {
            try check(requestGeneration)
            handleSessionFailure(error, generation: requestGeneration)
        }
    }

    private func loadEntryIdentity(userID: UUID, generation epoch: Int) async throws {
        async let user: AuthUser = authorized { token in try await self.api.user(accessToken: token) }
        if try await recoverDeletion(userID: userID, generation: epoch) { return }
        let verifiedUser = try await user
        try check(epoch)
        guard verifiedUser.id == userID else { throw AccountError.invalidResponse }
        sessionEnded = false
        if case .signedIn(let profile) = state, profile.id == userID { return }
        #if DEBUG
        NSLog("Kiko entry milestone=identity_verified uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        #endif
        state = .entryAuthenticated(userID: userID)
    }

    /// Preflight also covers cold restore. Recheck after profile denial covers acceptance
    /// between an earlier `none` and the profile SELECT, including concurrent foreground work.
    private func loadOwnProfile(userID: UUID, generation epoch: Int, verifyUser: Bool = false) async throws {
        if try await recoverDeletion(userID: userID, generation: epoch) { return }
        do {
            let active = try await requestCredentials(generation: epoch)
            if verifyUser {
                let user = try await api.user(accessToken: active.accessToken)
                try check(epoch)
                guard user.id == userID else { throw AccountError.invalidResponse }
            }
            let profile = try await api.profile(userID: userID, accessToken: active.accessToken)
            try check(epoch)
            guard profile.id == userID else { throw AccountError.invalidResponse }
            sessionEnded = false
            state = .signedIn(profile)
        } catch {
            try check(epoch)
            let profileError = error
            if try await recoverDeletion(userID: userID, generation: epoch) { return }
            throw profileError
        }
    }

    private func recoverDeletion(userID: UUID, generation epoch: Int) async throws -> Bool {
        do {
            let active = try await requestCredentials(generation: epoch)
            let receipt: AccountDeletionReceipt
            do { receipt = try await api.deletionStatus(accessToken: active.accessToken) }
            catch {
                try check(epoch)
                guard case .server(_, _, 401) = error as? AccountError else { throw error }
                let renewed = try await requestCredentials(generation: epoch, rejectedToken: active.accessToken)
                receipt = try await api.deletionStatus(accessToken: renewed.accessToken)
            }
            try check(epoch)
            guard credentials?.userID == userID else { throw AccountError.superseded }
            if receipt.status == .none { return false }
            guard receipt.isAccepted else { throw AccountError.invalidResponse }
            publishDeletionRecovery(userID: userID, receipt: receipt)
            return true
        } catch {
            try check(epoch)
            let ended: Bool
            if (error as? AccountError) == .sessionExpired { ended = true }
            else if case .server(let code, _, 401) = error as? AccountError { ended = code == "invalid_session" }
            else { ended = false }
            guard ended, credentials?.userID == userID else { throw error }
            publishDeletionRecovery(userID: userID, receipt: nil)
            return true
        }
    }

    private func publishDeletionRecovery(userID: UUID, receipt: AccountDeletionReceipt?) {
        // Fence every competing profile/status completion before synchronous root cleanup.
        generation += 1
        refreshTask?.task.cancel(); refreshTask = nil
        state = .deletionRecovery(userID: userID, receipt: receipt)
    }

    private func check(_ value: Int) throws {
        guard value == generation, !Task.isCancelled else { throw AccountError.superseded }
    }

    private func handleSessionFailure(_ error: Error, generation value: Int) {
        guard generation == value, (error as? AccountError) != .superseded else { return }
        if (error as? AccountError) == .sessionExpired {
            do {
                try storage.clear(); credentials = nil
                sessionEnded = true
                state = .signedOut
            }
            catch { state = .unavailable("Your secure session couldn't be removed. Please try again.") }
        } else {
            state = .unavailable("We couldn't load your account. Check your connection and try again.")
        }
    }
}
