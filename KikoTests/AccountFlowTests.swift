import XCTest
@testable import Kiko

final class AccountFlowTests: XCTestCase {
    func testEmailNormalizationDoesNotModifyPassword() throws {
        let input = try LoginInput(email: "  Traveler@EXAMPLE.com \n", password: "  pass word  ")
        XCTAssertEqual(input.email, "traveler@example.com")
        XCTAssertEqual(input.password, "  pass word  ")
    }

    func testExistingLoginDoesNotEnforceNewPasswordMinimum() throws {
        XCTAssertNoThrow(try LoginInput(email: "user@example.com", password: "old"))
    }

    func testRegistrationRequiresExactConfirmation() {
        XCTAssertThrowsError(try RegistrationInput(email: "user@example.com", password: "password ", confirmation: "password", ticket: "ticket"))
        XCTAssertNoThrow(try RegistrationInput(email: "user@example.com", password: "password ", confirmation: "password ", ticket: "ticket"))
    }

    func testRegistrationEnvelopeRequiresSignedTicket() throws {
        let valid = Data(#"{"next_step":"register","email":"user@example.com","registration_token":"signed-ticket"}"#.utf8)
        let outcome = try JSONDecoder().decode(LoginEnvelope.self, from: valid).outcome()
        guard case .registration(let challenge) = outcome else { return XCTFail("Expected explicit registration") }
        XCTAssertEqual(challenge.token, "signed-ticket")
        let malformed = Data(#"{"next_step":"register","email":"user@example.com"}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(LoginEnvelope.self, from: malformed).outcome())
    }

    func testInvalidCredentialsCannotDecodeAsRegistration() {
        let failure = Data(#"{"code":"invalid_credentials","message":"Email or password is incorrect."}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(LoginEnvelope.self, from: failure))
    }

    func testNumericAuthCodeUsesSymbolicErrorCode() throws {
        let data = Data(#"{"code":400,"error_code":"refresh_token_not_found","msg":"Raw upstream detail"}"#.utf8)
        let payload = try JSONDecoder().decode(APIErrorPayload.self, from: data)
        XCTAssertEqual(payload.symbolicCode, "refresh_token_not_found")
        XCTAssertNil(payload.message)
    }

    func testNumericOnlyAuthCodeFallsBackSafely() throws {
        let data = Data(#"{"code":400,"msg":"Raw upstream detail"}"#.utf8)
        let payload = try JSONDecoder().decode(APIErrorPayload.self, from: data)
        XCTAssertEqual(payload.symbolicCode, "request_failed")
        XCTAssertNil(payload.message)
    }

    func testLegacyStringCodeAndCuratedMessageStillDecode() throws {
        let data = Data(#"{"code":"invalid_credentials","message":"Email or password is incorrect."}"#.utf8)
        let payload = try JSONDecoder().decode(APIErrorPayload.self, from: data)
        XCTAssertEqual(payload.symbolicCode, "invalid_credentials")
        XCTAssertEqual(payload.message, "Email or password is incorrect.")
    }

    func testErrorCodeTakesPrecedenceOverLegacyCode() throws {
        let data = Data(#"{"code":"invalid_credentials","error_code":"user_banned"}"#.utf8)
        let payload = try JSONDecoder().decode(APIErrorPayload.self, from: data)
        XCTAssertEqual(payload.symbolicCode, "user_banned")
    }

    func testRecoveryOnlyAcceptsExactRouteAndRecoveryType() throws {
        let valid = URL(string: "kiko://auth/callback#type=recovery&access_token=access&refresh_token=refresh&expires_in=3600&token_type=bearer")!
        XCTAssertEqual(try RecoveryLink(url: valid).accessToken, "access")
        XCTAssertThrowsError(try RecoveryLink(url: URL(string: "kiko://other/callback#type=recovery")!))
        XCTAssertThrowsError(try RecoveryLink(url: URL(string: "kiko://auth/callback#type=signup")!))
    }
}
