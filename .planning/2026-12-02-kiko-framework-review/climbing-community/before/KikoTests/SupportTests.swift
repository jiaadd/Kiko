import XCTest
@testable import Kiko

// Regression source only: never executed during this task.
@MainActor
final class SupportTests: XCTestCase {
    func testFocus3CursorRetainsSourceAndMicroseconds() throws {
        let raw = "{\"timestamp\":\"2026-12-03T00:00:00.123456Z\",\"id\":\"00000000-0000-0000-0000-000000000001\",\"source\":\"social\"}"
        let cursor = try JSONDecoder().decode(SupportCursor.self, from: Data(raw.utf8))
        XCTAssertEqual(cursor.timestamp, "2026-12-03T00:00:00.123456Z")
        XCTAssertEqual(cursor.json["source"] as? String, "social")
    }
    func testFocus5ContactRejectsInjectedRecipientsAndInsecureWebsite() {
        XCTAssertNil(SupportConfiguration.mailURL("a@example.com?bcc=b@example.com"))
        XCTAssertNil(SupportConfiguration.website("http://example.com"))
        XCTAssertNil(SupportConfiguration.mailURL("yhxy@kiko.com\n"))
        XCTAssertEqual(SupportConfiguration.mailURL("yhxy@kiko.com")?.scheme, "mailto")
    }
    func testFocus3DedupeDoesNotMergeSources() {
        let id = UUID()
        let a = SupportReport(id: id, source: .video, targetType: "video", reason: "spam", details: "", createdAt: "2026-12-03T00:00:00Z", status: "pending", reviewedAt: nil, outcome: nil)
        let b = SupportReport(id: id, source: .social, targetType: "message", reason: "spam", details: "", createdAt: a.createdAt, status: "reviewing", reviewedAt: nil, outcome: nil)
        XCTAssertEqual(SupportReportsState.merge([a], [a,b]).count, 2)
    }
    func testFocus5ClearFencesSuspendedPageAndOldBusyCleanup() async {
        let fake = SupportSuspendedService(); let state = SupportReportsState(service: fake)
        let started = expectation(description: "page entered"); fake.started = { started.fulfill() }
        state.reload(); await fulfillment(of: [started], timeout: 1)
        let task = state.activeRequest; state.clear()
        fake.pending?.resume(returning: SupportPage(items: [], nextCursor: nil)); await task?.value
        XCTAssertTrue(state.items.isEmpty); XCTAssertFalse(state.loading); XCTAssertNil(state.error)
    }
    func testFocus3RepeatedCursorFailsWithoutDroppingExistingReports() async {
        let fake = SupportSuspendedService(); let state = SupportReportsState(service: fake)
        let cursor = SupportCursor(timestamp: "2026-12-03T00:00:00.123456Z", id: UUID(), source: .video)
        let first = expectation(description: "first page entered"); fake.started = { first.fulfill() }
        state.reload(); await fulfillment(of: [first], timeout: 1)
        var task = state.activeRequest; fake.pending?.resume(returning: SupportPage(items: [], nextCursor: cursor)); await task?.value
        XCTAssertTrue(state.canLoadMore)
        let older = expectation(description: "older page entered"); fake.started = { older.fulfill() }
        state.loadMore(); await fulfillment(of: [older], timeout: 1)
        task = state.activeRequest; fake.pending?.resume(returning: SupportPage(items: [], nextCursor: cursor)); await task?.value
        XCTAssertNotNil(state.error); XCTAssertTrue(state.canLoadMore); XCTAssertFalse(state.loading)
    }
    func testFocus5OldErrorCannotOverwriteFreshLoad() async {
        let fake = SupportSuspendedService(); let state = SupportReportsState(service: fake)
        let old = expectation(description: "old page entered"); fake.started = { old.fulfill() }
        state.reload(); await fulfillment(of: [old], timeout: 1)
        let oldTask = state.activeRequest, oldContinuation = fake.pending
        let fresh = expectation(description: "new page entered"); fake.started = { fresh.fulfill() }
        state.reload(); await fulfillment(of: [fresh], timeout: 1)
        let newTask = state.activeRequest
        oldContinuation?.resume(throwing: URLError(.networkConnectionLost)); await oldTask?.value
        XCTAssertTrue(state.loading); XCTAssertNil(state.error)
        fake.pending?.resume(returning: SupportPage(items: [], nextCursor: nil)); await newTask?.value
        XCTAssertFalse(state.loading); XCTAssertNil(state.error)
    }

}
@MainActor
private final class SupportSuspendedService: SupportServing {
    var started: (() -> Void)?
    var pending: CheckedContinuation<SupportPage, Error>?
    func bootstrap() async throws -> SupportConfiguration { throw URLError(.badServerResponse) }
    func report(id: UUID, source: SupportSource) async throws -> SupportReport { throw URLError(.badServerResponse) }
    func reports(cursor: SupportCursor?) async throws -> SupportPage {
        try await withCheckedThrowingContinuation { pending = $0; started?() }
    }
}
