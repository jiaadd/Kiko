import Foundation
import StoreKit

// Keep the commerce catalog key separate from the device's StoreKit identifier.
enum WalletStoreIdentifiers {
    static func appleID(for catalogID: String) -> String {
        #if DEBUG
        if Bundle.main.bundleIdentifier == "im.seex.sao2", catalogID == "ddpfjppcryvuodbh" {
            return "neiku_30"
        }
        #endif
        return catalogID
    }
}

struct WalletProduct: Decodable, Equatable {
    let productID: String
    let diamonds: Int
    let referenceUSD: String?
    init(productID: String, diamonds: Int, referenceUSD: String? = nil) {
        self.productID = productID; self.diamonds = diamonds; self.referenceUSD = referenceUSD
    }
    enum CodingKeys: String, CodingKey { case productID = "product_id", diamonds; case referenceUSD = "reference_usd" }
}
struct WalletSnapshot: Decodable {
    let wallet: CommunityWallet
    let catalogVersion: String
    let products: [WalletProduct]
    let verificationReady: Bool
    enum CodingKeys: String, CodingKey { case wallet, products; case catalogVersion = "catalog_version", verificationReady = "verification_ready" }
}
struct WalletOrder: Decodable {
    let orderID: UUID
    let appAccountToken: UUID
    let productID: String
    let diamonds: Int
    let catalogVersion: String
    enum CodingKeys: String, CodingKey { case orderID = "order_id", appAccountToken = "app_account_token", productID = "product_id", diamonds, catalogVersion = "catalog_version" }
    func matches(_ product: WalletProduct, catalog: String) -> Bool {
        orderID == appAccountToken && productID == product.productID && diamonds == product.diamonds && catalogVersion == catalog
    }
}
struct WalletConfirmation: Decodable {
    let transactionID: String
    let finishTransaction: Bool
    let outcome: String
    let wallet: CommunityWallet?
    enum CodingKeys: String, CodingKey { case transactionID = "transaction_id", finishTransaction = "finish_transaction", outcome, wallet }
    func permitsFinish(_ id: String) -> Bool {
        transactionID == id && finishTransaction && (outcome != "account_deleted" || wallet == nil) && ["credited", "already_credited", "credited_elsewhere", "revoked", "account_deleted"].contains(outcome)
    }
}
struct WalletCursor: Codable, Hashable {
    let timestamp: String
    let eventKey: String
    enum CodingKeys: String, CodingKey { case timestamp; case eventKey = "event_key" }
    var json: [String: String] { ["timestamp": timestamp, "event_key": eventKey] }
}
struct WalletCursorChain {
    private var seen: Set<WalletCursor> = []
    mutating func accept(_ cursor: WalletCursor) -> Bool { seen.insert(cursor).inserted }
}
struct WalletHistoryItem: Decodable {
    let eventKey: String
    let kind: String
    let amount: Int
    let createdAt: String
    enum CodingKeys: String, CodingKey { case eventKey = "event_key", kind, amount, createdAt = "created_at" }
    var explanation: String {
        switch kind {
        case "companion_reserve": return "Reserved for a companion reply"
        case "companion_reply": return "Spent on a companion reply"
        case "companion_release": return "Released from an incomplete companion reply"
        case "companion_photo": return "Spent on companion photos"
        case "trip_reserve": return "Reserved for AI trip plan"
        case "trip_commit": return "Spent on saved AI trip plan"
        case "trip_release": return "Trip plan reservation released (refund debt repaid first)"
        case "ai_reserve": return "Reserved for AI travel reply"
        case "ai_commit": return "Spent on saved AI travel reply"
        case "ai_release": return "AI reply reservation released (refund debt repaid first)"
        case "reserve": return "Reserved for post review"
        case "commit": return "Spent on approved post"
        case "release": return "Reservation released (refund debt repaid first)"
        case "refund": return "Purchase refunded (may create refund debt)"
        case "refund_reversal": return "Refund reversed"
        case "purchase": return "Coin purchase"
        case "promotional": return "Promotional Coins received"
        case "checkin": return "Daily check-in earned"
        default: return "Wallet update"
        }
    }
}
struct WalletHistoryPage: Decodable {
    let items: [WalletHistoryItem]
    let nextCursor: WalletCursor?
    enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" }
}
@MainActor
protocol WalletServing: AnyObject {
    func snapshot() async throws -> WalletSnapshot
    func begin(requestID: UUID, productID: String) async throws -> WalletOrder
    func verify(_ id: String) async throws -> WalletConfirmation
    func history(cursor: WalletCursor?) async throws -> WalletHistoryPage
}
@MainActor
final class WalletService: WalletServing {
    private let account: AccountStore
    private let transport: APITransport
    private let userID: UUID
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.account = account; self.userID = userID; transport = APITransport(configuration: configuration)
    }
    private func call<T: Decodable>(_ action: String, fields: [String: Any] = [:]) async throws -> T {
        var body = fields; body["action"] = action
        return try await account.authorized { token in
            try Task.checkCancellation()
            guard case .signedIn(let profile) = self.account.state, profile.id == self.userID else { throw CancellationError() }
            return try await self.transport.request("functions/v1/commerce", body: body, token: token)
        }
    }
    func snapshot() async throws -> WalletSnapshot { try await call("snapshot") }
    func begin(requestID: UUID, productID: String) async throws -> WalletOrder { try await call("begin_order", fields: ["request_id": requestID.uuidString, "product_id": productID]) }
    func verify(_ id: String) async throws -> WalletConfirmation {
        var fields = ["transaction_id": id]
        // StoreKit 1 still owns finishing. Read the matching Apple signature only.
        for await result in StoreKit.Transaction.unfinished {
            try Task.checkCancellation()
            guard case .verified(let transaction) = result, String(transaction.id) == id else { continue }
            fields["signed_transaction"] = result.jwsRepresentation
            break
        }
        return try await call("verify_transaction", fields: fields)
    }
    func history(cursor: WalletCursor?) async throws -> WalletHistoryPage {
        var fields: [String: Any] = ["limit": 20]; if let cursor { fields["cursor"] = cursor.json }
        return try await call("history", fields: fields)
    }
}
