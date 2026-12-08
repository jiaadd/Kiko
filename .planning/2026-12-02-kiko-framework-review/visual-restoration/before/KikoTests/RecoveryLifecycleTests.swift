import XCTest
@testable import Kiko

final class RecoveryLifecycleTests: XCTestCase {
    @MainActor
    func testPresentedRecoveryDefersRootReplacementUntilSuccessfulFinish() throws {
        var lifecycle = RecoveryLifecycle()
        let first = try XCTUnwrap(lifecycle.begin())
        XCTAssertTrue(lifecycle.markPresented(first))
        XCTAssertFalse(lifecycle.allowsForegroundRefresh)
        XCTAssertNil(lifecycle.begin())

        XCTAssertFalse(lifecycle.shouldReplaceRoot())
        XCTAssertTrue(lifecycle.hasDeferredRootReplacement)
        XCTAssertTrue(lifecycle.isCurrent(first))
        XCTAssertTrue(lifecycle.end(first))
        XCTAssertTrue(lifecycle.takeDeferredRootReplacement())
        XCTAssertFalse(lifecycle.hasDeferredRootReplacement)
        XCTAssertTrue(lifecycle.allowsForegroundRefresh)
        XCTAssertNotNil(lifecycle.begin())
    }

    @MainActor
    func testCancelReleasesDeferredRootReplacement() throws {
        var lifecycle = RecoveryLifecycle()
        let attempt = try XCTUnwrap(lifecycle.begin())
        XCTAssertTrue(lifecycle.markPresented(attempt))
        XCTAssertFalse(lifecycle.shouldReplaceRoot())
        XCTAssertTrue(lifecycle.end(attempt))
        XCTAssertTrue(lifecycle.takeDeferredRootReplacement())
        XCTAssertFalse(lifecycle.takeDeferredRootReplacement())
        XCTAssertTrue(lifecycle.shouldReplaceRoot())
    }

    @MainActor
    func testPreparingRootReplacementInvalidatesAndRejectsOldCompletion() throws {
        var lifecycle = RecoveryLifecycle()
        let first = try XCTUnwrap(lifecycle.begin())
        XCTAssertTrue(lifecycle.shouldReplaceRoot())
        XCTAssertTrue(lifecycle.invalidateForRootReplacement())
        let next = try XCTUnwrap(lifecycle.begin())

        XCTAssertFalse(lifecycle.markPresented(first))
        XCTAssertFalse(lifecycle.end(first))
        XCTAssertTrue(lifecycle.isCurrent(next))
        XCTAssertFalse(lifecycle.allowsForegroundRefresh)
        XCTAssertTrue(lifecycle.markPresented(next))
        XCTAssertTrue(lifecycle.end(next))
        XCTAssertTrue(lifecycle.allowsForegroundRefresh)
    }
}
