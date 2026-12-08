import XCTest
@testable import Kiko

final class CommunityModelTests: XCTestCase {
    func testUnavailableSavedItemDiscardsIdentityAndMedia() throws {
        let json = #"{"id":"01234567-89ab-4def-8123-456789abcdef","available":false,"caption":"Private caption","cover_url":"https://example.com/private.jpg","video_url":"https://example.com/private.mp4","author":{"id":"01234567-89ab-4def-8123-456789abcdef","display_name":"Private name"},"like_count":99,"is_saved":true}"#
        let video = try JSONDecoder().decode(CommunityVideo.self, from: Data(json.utf8))
        XCTAssertNil(video.author); XCTAssertNil(video.caption)
        XCTAssertNil(video.coverURL); XCTAssertNil(video.videoURL)
        XCTAssertEqual(video.likeCount, 0); XCTAssertFalse(video.isSaved)
    }

    func testCursorPreservesMicrosecondTimestampWithoutDateRoundTrip() throws {
        let json = #"{"timestamp":"2026-12-02T09:30:00.123456+00:00","id":"01234567-89ab-4def-8123-456789abcdef"}"#
        let cursor = try JSONDecoder().decode(PageCursor.self, from: Data(json.utf8))
        XCTAssertEqual(cursor.json["timestamp"], "2026-12-02T09:30:00.123456+00:00")
    }

    func testPageMergingDropsDuplicateVideoAtCursorBoundary() throws {
        let first = try video("01234567-89ab-4def-8123-456789abcdef")
        let second = try video("11234567-89ab-4def-8123-456789abcdef")
        let merged = CommunityValidation.merge([first], [first, second])
        XCTAssertEqual(merged.map(\.id), [first.id, second.id])
    }

    func testCaptionLimitAndBlankCommentValidation() throws {
        XCTAssertEqual(try CommunityValidation.caption("  A day in Paris \n"), "A day in Paris")
        XCTAssertThrowsError(try CommunityValidation.caption(String(repeating: "x", count: 501)))
        XCTAssertThrowsError(try CommunityValidation.comment(" \n "))
        XCTAssertEqual(try CommunityValidation.comment("  Beautiful!  "), "Beautiful!")
    }

    func testPreparedVideoLimitsRejectNonfiniteDurationAndOversize() {
        XCTAssertNoThrow(try PreparedVideo.validate(duration: 60, bytes: 30 * 1024 * 1024, width: 720, height: 1280))
        XCTAssertThrowsError(try PreparedVideo.validate(duration: .infinity, bytes: 100, width: 720, height: 1280))
        XCTAssertThrowsError(try PreparedVideo.validate(duration: 61, bytes: 100, width: 720, height: 1280))
        XCTAssertThrowsError(try PreparedVideo.validate(duration: 10, bytes: 30 * 1024 * 1024 + 1, width: 720, height: 1280))
    }

    func testResumePreparationKeepsVerifiedUploadSeparateFromMissingTarget() throws {
        let json = #"{"id":"01234567-89ab-4def-8123-456789abcdef","video_upload":null,"video_uploaded":true,"cover_uploaded":false,"cover_upload":{"url":"https://example.com/upload/cover","method":"PUT","headers":{"content-type":"image/jpeg","x-upsert":"false"}}}"#
        let preparation = try JSONDecoder().decode(UploadPreparation.self, from: Data(json.utf8))
        XCTAssertTrue(preparation.videoUploaded); XCTAssertNil(preparation.videoUpload)
        XCTAssertFalse(preparation.coverUploaded); XCTAssertEqual(preparation.coverUpload?.method, "PUT")
    }

    private func video(_ id: String) throws -> CommunityVideo {
        try JSONDecoder().decode(CommunityVideo.self, from: Data("{\"id\":\"\(id)\",\"available\":true,\"caption\":\"Travel\",\"status\":\"published\"}".utf8))
    }
}
