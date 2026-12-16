import Foundation

enum APIResult {
    case ok(JSONObject?)
    case err(code: Int, status: Int, msg: String, data: JSONObject?)

    var isOK: Bool {
        if case .ok = self { return true }
        return false
    }

    var message: String {
        switch self {
        case .ok: return ""
        case let .err(_, _, msg, _): return msg
        }
    }

    var data: JSONObject? {
        switch self {
        case let .ok(d): return d
        case let .err(_, _, _, d): return d
        }
    }

    var code: Int {
        switch self {
        case .ok: return 0
        case let .err(c, _, _, _): return c
        }
    }

    var status: Int {
        switch self {
        case .ok: return 200
        case let .err(_, s, _, _): return s
        }
    }
}

/// 服务端 HTTP 客户端。后端契约：JSON body / Bearer token，
/// 响应 {"code":0,"msg":"ok","data":{...}}，业务错误 code != 0。
/// 所有回调统一切回主线程；token 在调用线程快照，避免退出登录竞态。
final class API {
    static let shared = API()
    static let CODE_NO_CACHE = 50209      // 云端暂无缓存
    static let CODE_MAINTENANCE = 50301   // 维护 / 解析熔断
    static let CODE_NEED_LOGIN = 40103

    static let TIMEOUT_DEFAULT: TimeInterval = 20
    static let TIMEOUT_SLOW: TimeInterval = 70

    private let session: URLSession
    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 90
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg)
    }

    func get(_ path: String,
             auth: Bool = true,
             timeout: TimeInterval = API.TIMEOUT_DEFAULT,
             _ cb: @escaping (APIResult) -> Void) {
        call("GET", path, body: nil, auth: auth, timeout: timeout, tokenOverride: nil, cb)
    }

    func post(_ path: String,
              body: JSONObject,
              auth: Bool = true,
              timeout: TimeInterval = API.TIMEOUT_DEFAULT,
              tokenOverride: String? = nil,
              _ cb: @escaping (APIResult) -> Void) {
        call("POST", path, body: body, auth: auth, timeout: timeout, tokenOverride: tokenOverride, cb)
    }

    func del(_ path: String, _ cb: @escaping (APIResult) -> Void) {
        call("DELETE", path, body: nil, auth: true, timeout: API.TIMEOUT_DEFAULT, tokenOverride: nil, cb)
    }

    private func call(_ method: String,
                      _ path: String,
                      body: JSONObject?,
                      auth: Bool,
                      timeout: TimeInterval,
                      tokenOverride: String?,
                      _ cb: @escaping (APIResult) -> Void) {
        let token = auth ? (tokenOverride ?? Prefs.shared.token) : ""
        let urlString = Prefs.shared.server + path
        guard let url = URL(string: urlString) else {
            DispatchQueue.main.async { cb(.err(code: -1, status: 0, msg: "服务器地址不正确", data: nil)) }
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("LinkPlay-iOS/1.0.1", forHTTPHeaderField: "User-Agent")
        if auth && !token.isEmpty {
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        }

        session.dataTask(with: req) { data, response, error in
            let result: APIResult
            if let e = error {
                result = .err(code: -1, status: 0, msg: Self.netMessage(e), data: nil)
            } else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                result = Self.parse(status: status, data: data)
            }
            DispatchQueue.main.async { cb(result) }
        }.resume()
    }

    private static func parse(status: Int, data: Data?) -> APIResult {
        guard let data = data, !data.isEmpty else {
            return .err(code: -1, status: status, msg: "服务器返回空内容（HTTP \(status)）", data: nil)
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let obj = raw as? JSONObject else {
            let head = String(data: data, encoding: .utf8)?.replacingOccurrences(of: "\n", with: " ").prefix(80) ?? ""
            return .err(code: -2, status: status, msg: "响应不是 JSON（HTTP \(status)）：\(head)", data: nil)
        }
        let code = obj.lp_int("code", -1)
        let msg = obj.lp_string("msg")
        let d = obj.lp_dict("data")
        if code == 0 {
            return .ok(d)
        }
        return .err(code: code,
                    status: status,
                    msg: msg.isEmpty ? "请求失败（code=\(code)）" : msg,
                    data: d)
    }

    private static func netMessage(_ e: Error) -> String {
        let ns = e as NSError
        switch ns.code {
        case NSURLErrorNotConnectedToInternet:
            return "网络未连接，请检查网络"
        case NSURLErrorTimedOut:
            return "请求超时，服务器忙或网络不稳"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            return "域名解析失败，检查服务器地址或网络"
        case NSURLErrorNetworkConnectionLost:
            return "网络中断，请重试"
        default:
            break
        }
        let m = e.localizedDescription
        if m.localizedCaseInsensitiveContains("timed out") { return "请求超时，服务器忙或网络不稳" }
        if m.localizedCaseInsensitiveContains("not connected") { return "网络未连接，请检查网络" }
        if m.localizedCaseInsensitiveContains("dns") || m.localizedCaseInsensitiveContains("host") {
            return "域名解析失败，检查服务器地址或网络"
        }
        return "网络错误：\(m)"
    }
}
