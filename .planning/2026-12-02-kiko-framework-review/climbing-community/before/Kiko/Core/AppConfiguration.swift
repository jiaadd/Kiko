import Foundation

struct AppConfiguration {
    let supabaseURL: URL
    let publicAPIKey: String
    let termsURL: URL?
    let privacyURL: URL?
    let recoveryRedirect = "kiko://auth/callback"

    static func load(bundle: Bundle = .main) throws -> AppConfiguration {
        guard let url = bundle.url(forResource: "AppConfiguration", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
              let rawURL = values["SUPABASE_URL"], let baseURL = URL(string: rawURL), baseURL.scheme == "https",
              let key = values["SUPABASE_PUBLIC_KEY"], !key.isEmpty else { throw AccountError.invalidResponse }
        func httpsURL(_ key: String) -> URL? {
            guard let raw = values[key], let value = URL(string: raw), value.scheme == "https" else { return nil }
            return value
        }
        return AppConfiguration(supabaseURL: baseURL, publicAPIKey: key, termsURL: httpsURL("TERMS_URL"), privacyURL: httpsURL("PRIVACY_URL"))
    }
}
