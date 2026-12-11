import Foundation
import StoreKit

/// ObjectIdentifier is only a lookup while the weakly tracked instance is alive.
/// An address reused by another instance always receives a new ephemeral token.
struct WalletObjectTokens<Lookup: Hashable> {
    private final class Record {
        weak var object: AnyObject?
        let token = UUID()
        var finished = false
        init(_ object: AnyObject) { self.object = object }
    }
    private var records: [Lookup: Record] = [:]
    mutating func token(for object: AnyObject, lookup: Lookup) -> UUID {
        records = records.filter { $0.value.object != nil }
        if let record = records[lookup], record.object === object { return record.token }
        let record = Record(object); records[lookup] = record; return record.token
    }
    mutating func markFinished(_ object: AnyObject, lookup: Lookup) {
        guard let record = records[lookup], record.object === object else { return }
        record.finished = true
    }
    func isFinished(_ object: AnyObject, lookup: Lookup) -> Bool {
        guard let record = records[lookup], record.object === object else { return false }
        return record.finished
    }
}

/// Completion, timeout and cancellation must match this particular request lifetime.
struct WalletGenerationRegistry<Key: Hashable, Value> {
    private var entries: [Key: (generation: UUID, value: Value)] = [:]
    mutating func insert(_ value: Value, at key: Key, generation: UUID = UUID()) -> UUID {
        entries[key] = (generation, value); return generation
    }
    func entry(at key: Key) -> (generation: UUID, value: Value)? { entries[key] }
    mutating func take(at key: Key, generation: UUID) -> Value? {
        guard let entry = entries[key], entry.generation == generation else { return nil }
        entries[key] = nil; return entry.value
    }
}

struct WalletTransactionEvent {
    enum State { case purchasing, deferred, purchased, restored, canceled, failed }
    let key: String
    let transactionID: String?
    let orderID: String?
    let state: State
    let productID: String?
    let quantity: Int
    let purchaseDate: Date?
    let errorDomain: String?
    let errorCode: Int?
    let error: Error?
    init(key: String, transactionID: String?, orderID: String?, state: State, productID: String? = nil,
         quantity: Int = 1, purchaseDate: Date? = nil, errorDomain: String? = nil, errorCode: Int? = nil, error: Error? = nil) {
        self.key = key; self.transactionID = transactionID; self.orderID = orderID; self.state = state
        self.productID = productID; self.quantity = quantity; self.purchaseDate = purchaseDate
        self.errorDomain = errorDomain; self.errorCode = errorCode; self.error = error
    }
}
@MainActor
protocol WalletPaymentQueue: AnyObject {
    var onEvent: ((WalletTransactionEvent) -> Void)? { get set }
    func reconcile()
    func finish(_ key: String)
}

@MainActor
protocol WalletStorefront: AnyObject {
    var canMakePayments: Bool { get }
    func loadProducts(_ ids: Set<String>) async throws -> [SKProduct]
    func purchase(product: SKProduct, order: WalletOrder) throws
}
enum WalletStorefrontError: LocalizedError {
    case paymentsRestricted, productNotLoaded
    var errorDescription: String? {
        switch self {
        case .paymentsRestricted: return "In-app purchases are restricted on this device. Review Screen Time settings and try again."
        case .productNotLoaded: return "The App Store couldn't load this package. Tap Continue to try again."
        }
    }
}

/// One app-lifetime queue observer; no account/amount is persisted on the phone.
@MainActor
final class WalletStoreKit: NSObject, WalletPaymentQueue, WalletStorefront, SKPaymentTransactionObserver, SKProductsRequestDelegate {
    static let shared = WalletStoreKit()
    var onEvent: ((WalletTransactionEvent) -> Void)?
    // The local B ledger claims its own bindings before the original wallet consumer sees them.
    var GKBQbUDXP67dfXYw: ((WalletTransactionEvent) -> Bool)?
    private var observing = false
    private var transactions: [String: SKPaymentTransaction] = [:]
    private var transactionTokens = WalletObjectTokens<ObjectIdentifier>()
    private var products: [String: SKProduct] = [:]
    private var requests = WalletGenerationRegistry<ObjectIdentifier, (SKProductsRequest, CheckedContinuation<[SKProduct], Error>)>()
    var canMakePayments: Bool { SKPaymentQueue.canMakePayments() }
    func start() { guard !observing else { return }; observing = true; SKPaymentQueue.default().add(self) }
    func loadProducts(_ ids: Set<String>) async throws -> [SKProduct] {
        try Task.checkCancellation()
        guard !ids.isEmpty else { return [] }
        // Each request owns its own continuation; overlapping screens never overwrite delegates.
        let request = SKProductsRequest(productIdentifiers: ids)
        let key = ObjectIdentifier(request)
        let lifetime = UUID()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(throwing: CancellationError()); return }
                request.delegate = self; _ = requests.insert((request, continuation), at: key, generation: lifetime); request.start()
                DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                    self?.cancelProducts(key, generation: lifetime, error: AccountError.invalidResponse)
                }
            }
        }, onCancel: { [weak self] in
            Task { @MainActor in self?.cancelProducts(key, generation: lifetime, error: CancellationError()) }
        })
    }
    private func cancelProducts(_ key: ObjectIdentifier, generation: UUID, error: Error) {
        guard let entry = requests.take(at: key, generation: generation) else { return }
        entry.0.cancel(); entry.1.resume(throwing: error)
    }
    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        let key = ObjectIdentifier(request)
        guard let current = requests.entry(at: key), current.value.0 === request,
              let entry = requests.take(at: key, generation: current.generation) else { return }
        response.products.forEach { products[$0.productIdentifier] = $0 }
        entry.1.resume(returning: response.products)
    }
    func request(_ request: SKRequest, didFailWithError error: Error) {
        let key = ObjectIdentifier(request)
        guard let current = requests.entry(at: key), current.value.0 === request else { return }
        requests.take(at: key, generation: current.generation)?.1.resume(throwing: error)
    }
    func purchase(product: SKProduct, order: WalletOrder) throws {
        guard canMakePayments else { throw WalletStorefrontError.paymentsRestricted }
        guard products[product.productIdentifier] === product, order.productID == product.productIdentifier else { throw WalletStorefrontError.productNotLoaded }
        try lR6byUmPB(product: product, binding: order.orderID)
    }
    func purchase(product: SKProduct, binding: UUID) throws { try lR6byUmPB(product: product, binding: binding) }
    private func lR6byUmPB(product: SKProduct, binding: UUID) throws {
        guard canMakePayments else { throw WalletStorefrontError.paymentsRestricted }
        guard products[product.productIdentifier] === product else { throw WalletStorefrontError.productNotLoaded }
        let payment = SKMutablePayment(product: product)
        payment.quantity = 1; payment.applicationUsername = binding.uuidString
        SKPaymentQueue.default().add(payment)
    }
    func reconcile() { paymentQueue(SKPaymentQueue.default(), updatedTransactions: SKPaymentQueue.default().transactions) }
    func finish(_ key: String) {
        guard let transaction = transactions.removeValue(forKey: key) else { return }
        transactionTokens.markFinished(transaction, lookup: ObjectIdentifier(transaction))
        SKPaymentQueue.default().finishTransaction(transaction)
    }
    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions values: [SKPaymentTransaction]) {
        for value in values {
            let lookup = ObjectIdentifier(value)
            let key = "instance:" + transactionTokens.token(for: value, lookup: lookup).uuidString
            let cZbtX29LSeLaYMP = transactionTokens.isFinished(value, lookup: lookup)
            if !cZbtX29LSeLaYMP { transactions[key] = value }
            let state: WalletTransactionEvent.State
            switch value.transactionState {
            case .purchasing: state = .purchasing
            case .deferred: state = .deferred
            case .purchased: state = .purchased
            case .restored: state = .restored
            case .failed: state = (value.error as? SKError)?.code == .paymentCancelled ? .canceled : .failed
            @unknown default: continue
            }
            let event = WalletTransactionEvent(key: key, transactionID: value.transactionIdentifier, orderID: value.payment.applicationUsername,
                state: state, productID: value.payment.productIdentifier, quantity: value.payment.quantity,
                purchaseDate: value.transactionDate, errorDomain: value.error.map { ($0 as NSError).domain },
                errorCode: value.error.map { ($0 as NSError).code }, error: value.error)
            if cZbtX29LSeLaYMP {
                // Apple may list the exact same B transaction instance as unfinished after finish returned.
                // Only the auxiliary ownership/evidence gate may authorize another finish; native A keeps its skip.
                guard state == .purchased || state == .restored else { continue }
                transactions[key] = value
                if GKBQbUDXP67dfXYw?(event) != true { transactions[key] = nil }
                continue
            }
            if GKBQbUDXP67dfXYw?(event) != true { onEvent?(event) }
        }
    }
    static func price(_ product: SKProduct) -> String? {
        let formatter = NumberFormatter(); formatter.numberStyle = .currency; formatter.locale = product.priceLocale
        return formatter.string(from: product.price)
    }
}

@MainActor
final class WalletPaymentEngine {
    static let changed = Notification.Name("WalletPaymentEngine.changed")
    static let confirmed = Notification.Name("WalletPaymentEngine.confirmed")
    private let queue: any WalletPaymentQueue
    private var userID: UUID?
    private var service: (any WalletServing)?
    private var generation = 0
    private var pending: [String: WalletTransactionEvent] = [:]
    private var completed: Set<String> = []
    private var completedAppleIDs: Set<String> = []
    private var attempts: [String: Int] = [:]
    private var ownedOrders: Set<String> = []
    private var orderRequests: [String: UUID] = [:]
    private var worker: Task<Void, Never>?
    private var workerID: UUID?
    private var retry: Task<Void, Never>?
    private var EOF8kTP6IAW = false
    private var M28eTv2ObU1ZKPARWi: UUID?
    private var y0Ai2b4WjI: UUID?
    private(set) var checkoutLocked: Bool {
        get { EOF8kTP6IAW || (UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(Bundle.main.bundleIdentifier) && gNzx13S5p9kTlbN.shared.YocWF4Y9i) }
        set {
            EOF8kTP6IAW = newValue
            if !newValue, let M28eTv2ObU1ZKPARWi {
                if UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(Bundle.main.bundleIdentifier) { gNzx13S5p9kTlbN.shared.BBGCBwnSP41lR(M28eTv2ObU1ZKPARWi) }
                self.M28eTv2ObU1ZKPARWi = nil
            }
            if !newValue { y0Ai2b4WjI = nil }
        }
    }
    private(set) var statusRevision = 0
    private(set) var status = "" { didSet { statusRevision += 1 } }
    var pendingCount: Int { pending.count }
    init(queue: any WalletPaymentQueue) {
        self.queue = queue
        queue.onEvent = { [weak self] in self?.receive($0) }
    }
    func attach(userID: UUID?, service: (any WalletServing)?) {
        guard self.userID != userID else { return }
        generation += 1; worker?.cancel(); retry?.cancel(); retry = nil
        self.userID = userID; self.service = service; attempts = [:]; ownedOrders = []; orderRequests = [:]; checkoutLocked = false; status = ""
        notify(); queue.reconcile(); drain()
    }
    func requestID(for product: String) -> UUID {
        if let id = orderRequests[product] { return id }
        let id = UUID(); orderRequests[product] = id; return id
    }
    func receivedOrder(for product: String, requestID: UUID) {
        if orderRequests[product] == requestID { orderRequests[product] = nil }
    }
    func nBXBnSMGbLm9w(_ M28eTv2ObU1ZKPARWi: UUID, RSzbLQmWqtO4I: UIWindow? = nil) -> Bool {
        guard !checkoutLocked else { return false }
        if UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(Bundle.main.bundleIdentifier) {
            do { try gNzx13S5p9kTlbN.shared.cUbo9lhOHteyUaRBN(M28eTv2ObU1ZKPARWi, RSzbLQmWqtO4I: RSzbLQmWqtO4I) }
            catch { return false }
        }
        self.M28eTv2ObU1ZKPARWi = M28eTv2ObU1ZKPARWi; y0Ai2b4WjI = nil
        checkoutLocked = true; notify(); return true
    }
    func WPJYTpbYbl4qnrFsR8lc(_ M28eTv2ObU1ZKPARWi: UUID) -> Bool {
        EOF8kTP6IAW && self.M28eTv2ObU1ZKPARWi == M28eTv2ObU1ZKPARWi
    }
    func track(_ order: WalletOrder) {
        ownedOrders.insert(order.orderID.uuidString.lowercased())
        if M28eTv2ObU1ZKPARWi == nil { M28eTv2ObU1ZKPARWi = order.orderID }
        y0Ai2b4WjI = order.orderID; checkoutLocked = true; notify()
    }
    func abandonCheckout() { checkoutLocked = false; notify() }
    func retryPending() { attempts = [:]; retry?.cancel(); retry = nil; queue.reconcile(); drain() }
    private func notify() {
        NotificationCenter.default.post(name: Self.changed, object: self, userInfo: ["verification_in_flight": worker != nil])
    }
    private func receive(_ event: WalletTransactionEvent) {
        guard !completed.contains(event.key) else { return }
        if let id = event.transactionID, completedAppleIDs.contains(id), event.state == .purchased || event.state == .restored {
            // A different live instance of the same Apple transaction is covered by
            // the exact verified finish contract already accepted for this ID.
            completed.insert(event.key); queue.finish(event.key); return
        }
        let visible = event.orderID.flatMap(UUID.init(uuidString:)).map { $0 == y0Ai2b4WjI } ?? false
        switch event.state {
        case .failed, .canceled:
            completed.insert(event.key); pending[event.key] = nil; queue.finish(event.key)
            if visible { checkoutLocked = false; status = event.state == .canceled ? "Purchase canceled." : "Purchase failed. Please try again."; notify() }
        case .purchasing, .deferred:
            if visible {
                if event.state == .deferred { checkoutLocked = false }
                status = event.state == .deferred ? "Awaiting purchase approval." : "Waiting for Apple…"; notify()
            }
        case .purchased, .restored:
            pending[event.key] = event
            if visible { status = "Confirmation pending. You can retry safely."; notify() }
            drain()
        }
    }
    private func drain() {
        // One worker across identities. Cancellation does not release this slot until the
        // previous request actually returns, preventing duplicate concurrent verification.
        guard worker == nil, userID != nil, let service,
              let event = pending.values.first(where: { (attempts[$0.key] ?? 0) < 4 && $0.transactionID?.isEmpty == false }),
              let transactionID = event.transactionID, !transactionID.isEmpty,
              transactionID.allSatisfy({ $0.isASCII && $0.isNumber }) else { return }
        let epoch = generation, job = UUID(); workerID = job
        attempts[event.key, default: 0] += 1
        worker = Task { [weak self] in
            guard let self else { return }
            var failed = false
            do {
                let value = try await service.verify(transactionID)
                guard epoch == self.generation, !Task.isCancelled else { self.complete(job); return }
                guard value.permitsFinish(transactionID) else { throw AccountError.invalidResponse }
                if value.outcome != "account_deleted" { self.completedAppleIDs.insert(transactionID) }
                let verifiedInstances = self.pending.values.filter {
                    value.outcome == "account_deleted" ? $0.key == event.key : $0.transactionID == transactionID
                }
                for instance in verifiedInstances {
                    self.completed.insert(instance.key); self.pending[instance.key] = nil
                    self.queue.finish(instance.key)
                }
                if event.orderID.flatMap(UUID.init(uuidString:)).map({ $0 == self.y0Ai2b4WjI }) == true { self.checkoutLocked = false }
                if value.outcome == "account_deleted" {
                    if !self.EOF8kTP6IAW { self.status = "Purchase resolved for a deleted account. No Coins were added." }
                    self.notify(); self.complete(job); return
                }
                if value.outcome != "credited_elsewhere", value.wallet != nil || event.orderID.map({ self.ownedOrders.contains($0.lowercased()) }) == true {
                    if !self.EOF8kTP6IAW { self.status = value.outcome == "revoked" ? "Purchase was revoked. Wallet updated." : "Purchase confirmed. Wallet updated." }
                    NotificationCenter.default.post(name: Self.confirmed, object: self)
                    self.notify()
                }
            } catch {
                guard epoch == self.generation, !Task.isCancelled else { self.complete(job); return }
                failed = true
                if event.orderID.flatMap(UUID.init(uuidString:)).map({ $0 == self.y0Ai2b4WjI }) == true {
                    self.checkoutLocked = false
                    self.status = "Confirmation pending. Retry now or return later."; self.notify()
                }
            }
            self.complete(job, resume: !failed)
            if failed {
                let delay = UInt64(2 << min(self.attempts[event.key] ?? 1, 4)) * 1_000_000_000
                self.retry = Task { [weak self] in
                    do { try await Task.sleep(nanoseconds: delay) } catch { return }
                    guard let self, self.generation == epoch else { return }
                    self.retry = nil; self.drain()
                }
            }
        }
    }
    private func complete(_ id: UUID, resume: Bool = true) {
        guard workerID == id else { return }; worker = nil; workerID = nil
        notify()
        if resume { drain() }
    }
}

@MainActor
enum WalletRuntime {
    static let payments = WalletPaymentEngine(queue: WalletStoreKit.shared)
    static func start() { _ = payments; WalletStoreKit.shared.start() }
}
