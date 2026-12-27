import Foundation

// MARK: - WebDAV 传输层（纯 Foundation，坚果云 / Nextcloud / 自建 NAS 均可）

struct WebDAVConfig: Codable, Equatable, Sendable {
    var serverURL: String = ""
    var username: String = ""
    var remotePath: String = "Ledger/ledger.enc"
    var autoSync: Bool = true

    var cleanServer: String {
        var s = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty && !s.contains("://") { s = "https://" + s }
        return s
    }

    var normalizedRemotePath: String {
        let parts = remotePath.split(separator: "/").map(String.init).filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        return parts.isEmpty ? "Ledger/ledger.enc" : parts.joined(separator: "/")
    }

    var isConfigured: Bool {
        guard let url = URL(string: cleanServer), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return false }
        return url.host != nil && !username.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

enum WebDAVMethod: String, Sendable {
    case get = "GET"
    case put = "PUT"
    case head = "HEAD"
    case propfind = "PROPFIND"
    case mkcol = "MKCOL"
}

enum WebDAVError: LocalizedError {
    case invalidConfig
    case badStatus(Int, String)
    case emptyPayload
    case network(String)
    case decryption

    var errorDescription: String? {
        switch self {
        case .invalidConfig: return "WebDAV 配置不完整：请填写服务器地址、账号和 App 密码"
        case .badStatus(let code, let msg):
            switch code {
            case 401: return "账号或 App 密码不正确（401）"
            case 403: return "没有权限访问该目录（403）：\(msg)"
            case 404: return "远端还没有账单文件（404）"
            case 409: return "远端目录不存在（409）"
            case 423: return "远端文件被锁定（423），请稍后再试"
            case 507: return "远端空间不足（507）"
            default: return "WebDAV 返回 \(code)：\(msg)"
            }
        case .emptyPayload: return "远端账单文件为空"
        case .network(let m): return "网络错误：\(m)"
        case .decryption: return "解密失败：密码不对，或远端文件不是本 App 的加密账本"
        }
    }
}

struct WebDAVResponse: Sendable {
    var status: Int
    var data: Data
    var etag: String?
}

protocol WebDAVTransporting: Sendable {
    func send(_ request: URLRequest) async throws -> WebDAVResponse
}

struct URLSessionWebDAVTransport: WebDAVTransporting {
    var session: URLSession = .shared

    func send(_ request: URLRequest) async throws -> WebDAVResponse {
        do {
            let (data, resp) = try await session.data(for: request)
            let http = resp as? HTTPURLResponse
            return WebDAVResponse(status: http?.statusCode ?? -1, data: data, etag: http?.value(forHTTPHeaderField: "ETag"))
        } catch {
            throw WebDAVError.network(error.localizedDescription)
        }
    }
}

enum WebDAVRequestFactory {
    static func authHeader(username: String, password: String) -> String {
        let raw = "\(username):\(password)"
        return "Basic " + Data(raw.utf8).base64EncodedString()
    }

    /// 拼接远端完整 URL（保留服务器地址自带的反向代理路径）
    static func url(config: WebDAVConfig, remote: String) -> URL? {
        guard let base = URL(string: config.cleanServer), let scheme = base.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = base.host else { return nil }
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = host
        if let port = base.port { comps.port = port }
        if let user = base.user { comps.user = user }
        if let pass = base.password { comps.password = pass }
        let baseParts = base.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        let extra = remote.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        let all = baseParts + extra
        comps.percentEncodedPath = "/" + all.map { part in
            part.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? part
        }.joined(separator: "/")
        return comps.url
    }

    static func fileURL(config: WebDAVConfig) -> URL? {
        url(config: config, remote: config.normalizedRemotePath)
    }

    /// 需要依次确保存在的目录（不含根）：Ledger、Ledger/Sub ...
    static func collectionURLs(config: WebDAVConfig) -> [URL] {
        let parts = config.normalizedRemotePath.split(separator: "/").map(String.init)
        guard parts.count > 1 else { return [] }
        var out: [URL] = []
        for i in 1..<parts.count {
            let p = parts.prefix(i).joined(separator: "/")
            if let u = url(config: config, remote: p) { out.append(u) }
        }
        return out
    }

    static func request(
        method: WebDAVMethod, url: URL, config: WebDAVConfig, password: String,
        body: Data? = nil, contentType: String? = nil, depth: String? = nil
    ) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method.rawValue
        req.timeoutInterval = 30
        req.setValue(authHeader(username: config.username, password: password), forHTTPHeaderField: "Authorization")
        req.setValue("Ledger iOS/4.0", forHTTPHeaderField: "User-Agent")
        if let body = body {
            req.httpBody = body
            if let ct = contentType { req.setValue(ct, forHTTPHeaderField: "Content-Type") }
        }
        if let depth = depth { req.setValue(depth, forHTTPHeaderField: "Depth") }
        return req
    }
}