import XCTest
@testable import Kiko

final class SocialRealtimeTests: XCTestCase {
    @MainActor
    func testOnlyOwnRecipientInsertProducesKnownInvalidation() {
        let user = UUID()
        func payload(_ recipient: UUID, kind: String = "messages", type: String = "INSERT", table: String = "social_events") -> [String: Any] {
            ["data": ["schema": "public", "table": table, "type": type,
                       "record": ["user_id": recipient.uuidString, "kind": kind]]]
        }
        XCTAssertEqual(SocialRealtime.eventKind(payload: payload(user), userID: user), .messages)
        XCTAssertNil(SocialRealtime.eventKind(payload: payload(UUID()), userID: user))
        XCTAssertNil(SocialRealtime.eventKind(payload: payload(user, kind: "message_body"), userID: user))
        XCTAssertNil(SocialRealtime.eventKind(payload: payload(user, type: "DELETE"), userID: user))
        XCTAssertNil(SocialRealtime.eventKind(payload: payload(user, table: "messages"), userID: user))
        XCTAssertNil(SocialRealtime.eventKind(payload: ["record": ["user_id": user.uuidString]], userID: user))
    }
}
