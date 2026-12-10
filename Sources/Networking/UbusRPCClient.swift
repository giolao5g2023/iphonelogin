import Foundation

enum UbusRPCError: Error, LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case rpcCode(Int, String)
    case missingToken

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Pháº£n há»“i HTTP khÃ´ng há»£p lá»‡ tá»« ubus."
        case .httpStatus(let code): return "Lá»—i HTTP \(code) khi gá»i ubus."
        case .rpcCode(let code, let msg): return "ubus tráº£ lá»—i \(code): \(msg)"
        case .missingToken: return "KhÃ´ng nháº­n Ä‘Æ°á»£c phiÃªn Ä‘Äƒng nháº­p ubus."
        }
    }
}

actor UbusRPCClient {
    private let session: URLSession
    private var rpcToken: String?

    init(timeout: TimeInterval = 4.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 2.0
        self.session = URLSession(configuration: config)
    }

    func login(endpointURL: URL, username: String, password: String) async throws -> String {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "call",
            "params": [
                "00000000000000000000000000000000",
                "session",
                "login",
                ["username": username, "password": password]
            ]
        ]

        let rootObj = try await postJSON(url: endpointURL, payload: payload)
        guard let result = rootObj["result"] as? [Any],
              let code = result.first as? Int,
              code == 0,
              result.count > 1,
              let body = result[1] as? [String: Any],
              let token = body["ubus_rpc_session"] as? String,
              !token.isEmpty else {
            throw UbusRPCError.missingToken
        }

        self.rpcToken = token
        return token
    }

    func call(endpointURL: URL, object: String, method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
        guard let token = rpcToken else { throw UbusRPCError.missingToken }

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": Int.random(in: 10...999999),
            "method": "call",
            "params": [token, object, method, params]
        ]

        let rootObj = try await postJSON(url: endpointURL, payload: payload)
        guard let result = rootObj["result"] as? [Any],
              let code = result.first as? Int else {
            throw UbusRPCError.invalidResponse
        }
        guard code == 0 else {
            throw UbusRPCError.rpcCode(code, "Lá»—i gá»i \(object).\(method)")
        }
        if result.count > 1, let dict = result[1] as? [String: Any] {
            return dict
        }
        return [:]
    }

    private func postJSON(url: URL, payload: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UbusRPCError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw UbusRPCError.httpStatus(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UbusRPCError.invalidResponse
        }
        return json
    }
}
