import Foundation

struct APIErrorPayload: Decodable {
    let code: String?
    let errorCode: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case code, message
        case errorCode = "error_code"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try? container.decode(String.self, forKey: .code)
        errorCode = try? container.decode(String.self, forKey: .errorCode)
        message = try? container.decode(String.self, forKey: .message)
    }

    var symbolicCode: String {
        for value in [errorCode, code] {
            if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return "request_failed"
    }
}

final class APITransport {
    private let configuration: AppConfiguration
    private let session: URLSession

    init(configuration: AppConfiguration, requestTimeout: TimeInterval = 25, resourceTimeout: TimeInterval = 40) {
        self.configuration = configuration
        let options = URLSessionConfiguration.ephemeral
        options.urlCache = nil
        options.httpCookieStorage = nil
        options.httpShouldSetCookies = false
        options.requestCachePolicy = .reloadIgnoringLocalCacheData
        options.timeoutIntervalForRequest = requestTimeout
        options.timeoutIntervalForResource = resourceTimeout
        session = URLSession(configuration: options)
    }

    func request<T: Decodable>(_ path: String, method: String = "POST", body: [String: Any]? = nil,
                               token: String? = nil, query: [URLQueryItem] = []) async throws -> T {
        let data = try await send(path, method: method, body: body, token: token, query: query)
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw AccountError.invalidResponse }
    }

    @discardableResult
    func send(_ path: String, method: String = "POST", body: [String: Any]? = nil,
              token: String? = nil, query: [URLQueryItem] = []) async throws -> Data {
        var components = URLComponents(url: configuration.supabaseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw AccountError.invalidResponse }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.setValue(configuration.publicAPIKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AccountError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let failure = try? JSONDecoder().decode(APIErrorPayload.self, from: data)
            let code = failure?.symbolicCode ?? "request_failed"
            // Only account endpoint messages are curated English copy. Never expose raw upstream diagnostics.
            let message: String
            if ["functions/v1/account", "functions/v1/community", "functions/v1/social"].contains(path), let safe = failure?.message, safe.count <= 200 { message = safe }
            else if http.statusCode == 429 { message = "Too many attempts. Please try again later." }
            else if http.statusCode == 401 { message = "Your session has expired. Please log in again." }
            else { message = "We couldn't complete your request. Please try again." }
            throw AccountError.server(code: code, message: message, status: http.statusCode)
        }
        return data
    }
}
