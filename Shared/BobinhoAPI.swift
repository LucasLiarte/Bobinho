import Foundation

enum APIError: LocalizedError {
    case badConfig
    case notFound
    case server(String)

    var errorDescription: String? {
        switch self {
        case .badConfig: return "O app está sem o endereço do Supabase."
        case .notFound: return "Não achei nenhum Bobinho com esse código."
        case .server(let msg): return "O servidor reclamou: \(msg)"
        }
    }
}

enum JSONCoding {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            let s = try c.decode(String.self)
            if let date = JSONCoding.parseDate(s) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "data inválida: \(s)")
        }
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// O Postgres manda datas com 6 casas depois da vírgula; o iOS prefere 3.
    static func parseDate(_ raw: String) -> Date? {
        var s = raw
        if let dot = s.firstIndex(of: ".") {
            let start = s.index(after: dot)
            var end = start
            while end < s.endIndex, s[end].isNumber { end = s.index(after: end) }
            let ms = String(s[start..<end].prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            s = String(s[..<start]) + ms + String(s[end...])
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

/// Conversa com o Supabase pelas funções do schema.sql.
enum BobinhoAPI {
    static func createPet(name: String) async throws -> PetState? {
        try await rpc("create_pet", ["p_name": name])
    }

    static func fetch(code: String) async throws -> PetState? {
        try await rpc("get_pet", ["p_code": code])
    }

    static func care(code: String, action: CareAction, actor: String) async throws -> PetState? {
        try await rpc("care", ["p_code": code, "p_action": action.rawValue, "p_actor": actor])
    }

    private static func rpc(_ function: String, _ body: [String: String]) async throws -> PetState? {
        guard let url = URL(string: Config.supabaseURL + "/rest/v1/rpc/" + function) else {
            throw APIError.badConfig
        }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Config.supabaseKey, forHTTPHeaderField: "apikey")
        // Chave antiga (anon, começa com "eyJ") também vai no Authorization.
        if Config.supabaseKey.hasPrefix("eyJ") {
            req.setValue("Bearer \(Config.supabaseKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.server(String(data: data, encoding: .utf8) ?? "erro desconhecido")
        }
        return try JSONCoding.decoder.decode([PetState].self, from: data).first
    }
}
