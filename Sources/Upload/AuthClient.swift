import Foundation

struct AuthSession {
    let accessToken: String
    let refreshToken: String
}

/// Supabase email + password sign-in. Tokens stay in memory (Phase 0).
struct AuthClient {
    var urlSession: URLSession = .shared

    private struct Tokens: Decodable {
        let access_token: String
        let refresh_token: String
    }

    func signIn(email: String, password: String) async throws -> AuthSession {
        let url = URL(string: "/auth/v1/token?grant_type=password", relativeTo: Config.supabaseURL)!.absoluteURL
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(Config.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["email": email, "password": password])
        let tokens: Tokens = try await Http.send(request, with: urlSession)
        return AuthSession(accessToken: tokens.access_token, refreshToken: tokens.refresh_token)
    }
}
