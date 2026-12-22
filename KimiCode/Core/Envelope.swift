import Foundation

/// kap-server 把所有 JSON 响应包在统一信封里：`{ code, msg, data, request_id }`。
/// `code == 0` 为成功；其余是业务错误码（见 `KapErrorCode`）。
struct Envelope<Payload: Decodable>: Decodable {
    let code: Int
    let msg: String
    let data: Payload?
    let requestID: String?

    enum CodingKeys: String, CodingKey {
        case code, msg, data
        case requestID = "request_id"
    }
}

/// 错误信封里 `data` 是 null，用它解码失败响应。
struct ErrorEnvelope: Decodable {
    /// 旧数字码；未映射的命名码以非零占位，原始字符串保留在 `namedCode`。
    let code: Int
    let namedCode: String?
    let msg: String
    let requestID: String?
    // 校验错误为数组，41307 为 {limit_bytes}，其余按协议允许任意 JSON。
    let details: JSONValue?

    var apiError: KapError {
        if let namedCode, namedCode != "PROMPT_NOT_FOUND" {
            return .namedAPI(code: namedCode, message: msg)
        }
        if code == KapErrorCode.requestBodyTooLarge,
           case let .number(value)? = details?["limit_bytes"],
           let bytes = Int(exactly: value), bytes > 0 {
            return .bodyTooLarge(limit: bytes)
        }
        return .api(code: code, message: msg)
    }

    enum CodingKeys: String, CodingKey {
        case code, msg, details
        case requestID = "request_id"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let legacyCode = try? container.decode(Int.self, forKey: .code) {
            code = legacyCode
            namedCode = nil
        } else {
            let name = try container.decode(String.self, forKey: .code)
            namedCode = name
            code = name == "PROMPT_NOT_FOUND" ? KapErrorCode.promptNotFound : -1
        }
        msg = try container.decode(String.self, forKey: .msg)
        requestID = try container.decodeIfPresent(String.self, forKey: .requestID)
        details = try container.decodeIfPresent(JSONValue.self, forKey: .details)
    }
}

/// 用得上的业务错误码，来自 `packages/kap-server/src/protocol/error-codes.ts`。
enum KapErrorCode {
    static let ok = 0
    static let validationFailed = 40001
    static let unauthorized = 40101
    /// 电脑上这个模型的 provider 没配凭证（第三方没填 API Key，或 Kimi 没登录）。
    static let modelCredentialMissing = 40111
    /// 电脑上这个模型的凭证被上游拒了（Key 无效 / 过期）。
    static let modelCredentialRejected = 40112
    /// 模型解析不到已配置的 provider（电脑上删了这个模型）。
    static let modelNotResolved = 40113
    static let notFound = 40401
    /// 排队 prompt 已开始执行或已不存在；新版信封使用字符串 `PROMPT_NOT_FOUND`。
    static let promptNotFound = 40402
    static let fileNotFound = 40409
    static let requestBodyTooLarge = 41307
    static let fileTooLarge = 41302
    static let filePathEscapesWorkspace = 41304
    static let approvalNotFound = 40404
    static let sessionBusy = 40901
    static let approvalAlreadyResolved = 40902
    static let remoteControlAlreadyRunning = 40903
    static let sessionLocked = 40931
    static let interactionExpired = 41001
    static let internalError = 50000
}

enum KapError: LocalizedError {
    /// HTTP 层失败（含 relay 的 401）。
    case http(status: Int, body: String)
    /// 信封里的旧数字业务错误码。
    case api(code: Int, message: String)
    /// 新版或未来新增的命名业务错误码，保留服务端原始字符串。
    case namedAPI(code: String, message: String)
    case decoding(underlying: any Error, context: String)
    case notConnected
    case cancelled

    static func bodyTooLarge(limit: Int) -> Self {
        let unit = 1024 * 1024
        let size = limit % unit == 0 ? "\(limit / unit) MiB" : "\(limit) 字节"
        return .api(code: KapErrorCode.requestBodyTooLarge, message: "当前请求上限为 \(size)。")
    }

    var errorDescription: String? {
        switch self {
        case let .http(status, body):
            if body.localizedCaseInsensitiveContains("not connected") { return "当前设备已离线。" }
            if status == 401 { return "鉴权失败（401）。登录可能已过期，请重新登录。" }
            if status == 413 { return "请求内容过大，请缩短消息或分批发送。" }
            if status == 404 { return "请求的资源或接口不存在（404）。请检查设备连接及 Kimi Code 版本兼容性。" }
            if status == 502 { return "隧道无法连到那台电脑（502）。确认它醒着且 `kimi rc` 还在跑。" }
            return "HTTP \(status)\(body.isEmpty ? "" : "：\(body.prefix(200))")"
        case let .api(code, message):
            // 这三个都是电脑那边的模型配置问题，不是手机登录过期：别引导重新登录。
            switch code {
            case KapErrorCode.requestBodyTooLarge:
                return "请求内容过大，请缩短消息或分批发送。\(message)"
            case KapErrorCode.modelCredentialMissing:
                return "电脑上这个模型还没配置凭证（API Key 或登录）。请在电脑上配好，或换一个模型。\n\(message)"
            case KapErrorCode.modelCredentialRejected:
                return "电脑上这个模型的凭证无效或已过期。请在电脑上更新，或换一个模型。\n\(message)"
            case KapErrorCode.modelNotResolved:
                return "电脑上找不到这个模型的配置，可能已被删除。请换一个模型。\n\(message)"
            case KapErrorCode.filePathEscapesWorkspace:
                return "无法访问此文件：路径超出当前工作区，或符号链接指向工作区外。请选择工作区内的文件。"
            case KapErrorCode.sessionLocked:
                return "此会话正在被电脑上的另一个进程占用，请关闭对应窗口后再试。"
            default:
                if message.localizedCaseInsensitiveContains("not connected") { return "当前设备已离线。" }
                return "\(message)（code \(code)）"
            }
        case let .namedAPI(code, message):
            if message.localizedCaseInsensitiveContains("not connected") { return "当前设备已离线。" }
            return "\(message)（code \(code)）"
        case let .decoding(underlying, context):
            return "解析 \(context) 失败：\(underlying)"
        case .notConnected:
            return "当前设备已离线。"
        case .cancelled:
            return "已取消。"
        }
    }

    /// 需要重新走登录流程的错误。
    var requiresReauth: Bool {
        switch self {
        case let .http(status, _): status == 401
        case let .api(code, _): code == KapErrorCode.unauthorized
        default: false
        }
    }

    /// 疑似 Kimi Code 升级导致的协议不兼容（字段解码失败、路由 404 或接口参数校验变更 40001）。
    var isLikelyProtocolMismatch: Bool {
        switch self {
        case .decoding:
            true
        case let .http(status, _):
            status == 404
        case let .api(code, _):
            code == KapErrorCode.validationFailed
        case .namedAPI, .notConnected, .cancelled:
            false
        }
    }

    static let protocolMismatchMessage = "你的KimiCode版本太新了，MoonCode正在加速适配新版KimiCode"

    static func isProtocolMismatch(_ error: any Error) -> Bool {
        (error as? KapError)?.isLikelyProtocolMismatch == true
    }

    /// 请求被任务或系统网络栈取消（`CancellationError` / `URLError.cancelled` / `KapError.cancelled`），属于正常中断而非错误。
    static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if case .cancelled = error as? KapError { return true }
        if (error as? URLError)?.code == .cancelled { return true }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
}
