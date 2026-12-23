import Foundation
import AntigravityQuotaCore

/// Errors that can occur when communicating with the Antigravity language_server quota service.
public enum QuotaServiceError: LocalizedError {
    case serverNotFound
    case invalidResponse
    case httpError(statusCode: Int)
    case decodingError(Error)
    case networkError(Error)
    
    public var errorDescription: String? {
        let lang = AppLanguage.currentPreference
        switch self {
        case .serverNotFound:
            return LocalizedStringKey.errorServerNotFound.string(for: lang)
        case .invalidResponse:
            return LocalizedStringKey.errorInvalidResponse.string(for: lang)
        case .httpError(let code):
            return LocalizedStringKey.errorHttp(code: code).string(for: lang)
        case .decodingError(let error):
            return LocalizedStringKey.errorDecoding(details: error.localizedDescription).string(for: lang)
        case .networkError(let error):
            return LocalizedStringKey.errorNetwork(details: error.localizedDescription).string(for: lang)
        }
    }
}

/// Result of fetching a quota summary, including whether it came from a remote SSH host.
public struct QuotaFetchResult {
    public let data: QuotaResponseData
    public let isRemote: Bool
    
    public init(data: QuotaResponseData, isRemote: Bool) {
        self.data = data
        self.isRemote = isRemote
    }
}

/// Protocol defining quota summary fetching capabilities.
public protocol QuotaServiceProtocol {
    func fetchQuotaSummary() async throws -> QuotaResponseData
    func fetchQuotaSummaryWithSource() async throws -> QuotaFetchResult
}

public extension QuotaServiceProtocol {
    func fetchQuotaSummaryWithSource() async throws -> QuotaFetchResult {
        let data = try await fetchQuotaSummary()
        return QuotaFetchResult(data: data, isRemote: false)
    }
}

/// Service responsible for executing Connect RPC requests to the local language_server.
public final class QuotaService: QuotaServiceProtocol {
    public static let shared = QuotaService()
    
    private let discovery: LanguageServerDiscovery
    let session: URLSession
    
    public init(discovery: LanguageServerDiscovery = .shared) {
        self.discovery = discovery
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3.0
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        self.session = URLSession(configuration: config, delegate: SelfSignedDelegate(), delegateQueue: nil)
    }
    
    deinit {
        session.invalidateAndCancel()
    }
    
    /// Fetches the live quota summary from the discovered local language_server, or falls back to remote SSH if enabled.
    public func fetchQuotaSummary() async throws -> QuotaResponseData {
        try await fetchQuotaSummaryWithSource().data
    }
    
    /// Fetches the live quota summary along with whether it was retrieved from a remote SSH host.
    public func fetchQuotaSummaryWithSource() async throws -> QuotaFetchResult {
        if let endpoint = await discovery.discoverEndpoint() {
            let data = try await fetchLocalQuota(endpoint: endpoint)
            return QuotaFetchResult(data: data, isRemote: false)
        }
        
        // Remote SSH Fallback
        let settings = AppSettings.shared
        let host = settings.remoteSSHHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if settings.enableRemoteSSH && !host.isEmpty {
            let data = try await RemoteSSHQuotaService.shared.fetchQuotaSummary(host: host)
            return QuotaFetchResult(data: data, isRemote: true)
        }
        
        throw QuotaServiceError.serverNotFound
    }
    
    private func fetchLocalQuota(endpoint: LanguageServerEndpoint) async throws -> QuotaResponseData {
        guard let url = endpoint.baseUrl?.appendingPathComponent("exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary") else {
            throw QuotaServiceError.serverNotFound
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3.0
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(endpoint.csrfToken, forHTTPHeaderField: "x-codeium-csrf-token")
        request.httpBody = "{}".data(using: .utf8)
        
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw QuotaServiceError.networkError(error)
        }
        
        guard let httpRes = response as? HTTPURLResponse else {
            throw QuotaServiceError.invalidResponse
        }
        
        guard httpRes.statusCode == 200 else {
            throw QuotaServiceError.httpError(statusCode: httpRes.statusCode)
        }
        
        do {
            let envelope = try JSONDecoder().decode(QuotaEnvelope.self, from: data)
            guard let responseData = envelope.response else {
                throw QuotaServiceError.invalidResponse
            }
            return responseData
        } catch {
            throw QuotaServiceError.decodingError(error)
        }
    }
}
