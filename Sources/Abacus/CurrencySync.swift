// Shared by the `Abacus` and `AbacusLite` targets (Sources/AbacusLite/CurrencySync.swift is a
// symlink to this file).
import Foundation
#if ABACUS_LITE
import AbacusLiteRS
#else
import AbacusRS
#endif

/// An error fetching exchange rates.
public enum CurrencySyncError: Error, Equatable, Sendable, LocalizedError {
    /// The response was not an HTTP response.
    case notHTTP
    /// The server answered with a non-2xx status code.
    case httpStatus(Int)
    /// The response body exceeded the size limit (in bytes).
    case responseTooLarge(limit: Int)
    /// The response body was not valid UTF-8.
    case invalidEncoding

    public var errorDescription: String? {
        switch self {
        case .notHTTP:
            return "The exchange-rate server did not return an HTTP response."
        case .httpStatus(let code):
            return "The exchange-rate server returned HTTP \(code)."
        case .responseTooLarge(let limit):
            return "The exchange-rate response was larger than \(limit) bytes."
        case .invalidEncoding:
            return "The exchange-rate response was not valid UTF-8."
        }
    }
}

/// Helper for fetching live currency exchange rates from the Frankfurter API
/// (https://api.frankfurter.dev/v1/latest?base=USD) using `URLSession`.
public enum CurrencySync: Sendable {
    /// Default Frankfurter API endpoint with USD base currency
    public static let defaultEndpoint = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD")!

    /// Largest response body accepted by default. A Frankfurter response is about 1 KB.
    public static let defaultMaxResponseBytes = 256 * 1024

    /// Fetches the latest exchange rates JSON string from Frankfurter API asynchronously.
    ///
    /// - Parameters:
    ///   - url: Target Frankfurter API endpoint URL.
    ///   - session: `URLSession` instance used to perform the HTTP request.
    ///   - maxResponseBytes: Stop reading and throw if the body is larger than this.
    /// - Returns: Raw JSON response string.
    /// - Throws: ``CurrencySyncError``, or the `URLError` from the request.
    public static func fetchLatestRates(
        from url: URL = defaultEndpoint,
        session: URLSession = .shared,
        maxResponseBytes: Int = defaultMaxResponseBytes
    ) async throws -> String {
        let (bytes, response) = try await session.bytes(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CurrencySyncError.notHTTP
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw CurrencySyncError.httpStatus(httpResponse.statusCode)
        }

        if httpResponse.expectedContentLength > Int64(maxResponseBytes) {
            throw CurrencySyncError.responseTooLarge(limit: maxResponseBytes)
        }

        var data = Data()
        data.reserveCapacity(min(max(Int(httpResponse.expectedContentLength), 0), maxResponseBytes))
        for try await byte in bytes {
            guard data.count < maxResponseBytes else {
                throw CurrencySyncError.responseTooLarge(limit: maxResponseBytes)
            }
            data.append(byte)
        }

        guard let jsonString = String(data: data, encoding: .utf8) else {
            throw CurrencySyncError.invalidEncoding
        }

        return jsonString
    }

    /// Fetches exchange rates and updates the provided `AbacusEngine`.
    ///
    /// - Parameters:
    ///   - engine: Target `AbacusEngine` instance.
    ///   - url: Target Frankfurter API endpoint URL.
    ///   - session: `URLSession` instance used to perform the HTTP request.
    public static func sync(
        engine: AbacusEngine,
        from url: URL = defaultEndpoint,
        session: URLSession = .shared
    ) async throws {
        let json = try await fetchLatestRates(from: url, session: session)
        try bridged { try engine.updateExchangeRates(jsonRates: json) }
    }
}
