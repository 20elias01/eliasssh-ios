import Foundation

struct HostRow: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let host: String
    let port: Int
    let user: String
    let grp: String?
    let flag: String?
}

struct CredRow: Codable {
    let password: String?
    let key: String?
}

struct EliasError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

@MainActor
final class EliasAPI: ObservableObject {
    static let shared = EliasAPI()

    @Published var loggedIn = false
    @Published var hosts: [HostRow] = []
    @Published var server: String = UserDefaults.standard.string(forKey: "elias.server") ?? "https://ssh.uploadiranelias.site"
    @Published var errorText = ""

    private var baseURL: URL {
        var s = server.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return URL(string: s) ?? URL(string: "https://ssh.uploadiranelias.site")!
    }

    private func call(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 20
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch {
            throw EliasError("ارتباط با سرور برقرار نشد")
        }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 {
            loggedIn = false
            throw EliasError("نشست تمام شد؛ دوباره وارد شو")
        }
        if code >= 400 {
            let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String ?? "خطای \(code)"
            throw EliasError(msg)
        }
        return data
    }

    func login(password: String) async {
        errorText = ""
        do {
            _ = try await call("api/login", method: "POST", body: ["password": password])
            UserDefaults.standard.set(server, forKey: "elias.server")
            loggedIn = true
            try await refreshHosts()
        } catch {
            errorText = error.localizedDescription
        }
    }

    func refreshHosts() async throws {
        let data = try await call("api/hosts")
        hosts = try JSONDecoder().decode([HostRow].self, from: data)
    }

    func creds(_ id: Int) async throws -> CredRow {
        let data = try await call("api/hosts/\(id)/creds")
        return try JSONDecoder().decode(CredRow.self, from: data)
    }

    func bootCheck() async {
        do {
            try await refreshHosts()
            loggedIn = true
        } catch {
            loggedIn = false
        }
    }

    func logout() {
        loggedIn = false
        let b = baseURL
        Task.detached {
            var req = URLRequest(url: b.appendingPathComponent("api/logout"))
            _ = try? await URLSession.shared.data(for: req)
        }
    }
}
