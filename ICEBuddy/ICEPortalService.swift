import Foundation

/// Network service that fetches train data exclusively from the ICE portal.
///
/// The ICE WiFi portal runs at `iceportal.de` and is accessible locally on the
/// train's onboard network. Requests to external hosts (e.g. `wifi.sncf`) are
/// **not** made here because they are unreachable from the ICE network and would
/// only add noise to the debug log (see bug report #1).
///
/// Empty-body responses (0 KB) from `iceportal.de` are handled gracefully:
/// a successful HTTP 200 with no/empty body is decoded as a zeroed-out model
/// rather than being treated as a connection error.
final class ICEPortalService {

    // MARK: - Constants

    enum Endpoint {
        static let baseURL = "https://iceportal.de"
        static let status = "/api1/rs/status"
        static let trip   = "/api1/rs/tripInfo/trip"
    }

    // MARK: - Private

    private let session: URLSession
    private let logger: DebugLogger
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .useDefaultKeys
        return d
    }()

    // MARK: - Init

    init(session: URLSession = .shared, logger: DebugLogger = .shared) {
        self.session = session
        self.logger = logger
    }

    // MARK: - Public API

    /// Fetches the current train status from the ICE portal.
    /// Returns `nil` only when the portal is completely unreachable
    /// (network error / non-200 HTTP status). A 200 response with an empty
    /// body returns a default `TrainStatus` instance so callers can still
    /// show the train as "connected to ICE WiFi".
    func fetchStatus() async throws -> TrainStatus {
        return try await fetch(endpoint: Endpoint.status, label: "status")
    }

    /// Fetches the current trip information from the ICE portal.
    func fetchTrip() async throws -> TripResponse {
        return try await fetch(endpoint: Endpoint.trip, label: "trip")
    }

    // MARK: - Generic fetch helper

    private func fetch<T: Decodable>(endpoint: String, label: String) async throws -> T {
        guard let url = URL(string: Endpoint.baseURL + endpoint) else {
            throw URLError(.badURL)
        }

        let startTime = Date()
        logger.log(.network, "→ GET \(url.absoluteString)")

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(from: url)
        } catch {
            logger.log(.networkError, "Fehler bei \(label)", detail: error.localizedDescription)
            throw error
        }

        let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
        let kbSize  = String(format: "%.1f", Double(data.count) / 1024.0)

        guard let http = response as? HTTPURLResponse else {
            logger.log(.networkError, "Fehler bei \(label)", detail: "Keine HTTP-Antwort")
            throw URLError(.badServerResponse)
        }

        guard (200...299).contains(http.statusCode) else {
            let detail = "HTTP \(http.statusCode)"
            logger.log(.networkError, "Fehler bei \(label)", detail: detail)
            throw URLError(.badServerResponse)
        }

        logger.log(.networkOK, "← \(http.statusCode) \(label) (\(elapsed) ms, \(kbSize) KB)")

        // --- KEY FIX ---
        // The ICE portal sometimes responds with an empty body (0 bytes) while
        // still returning HTTP 200. Previously the app treated this as a parse
        // failure, logged "not connected", and then fell back to wifi.sncf
        // endpoints that are unreachable from the ICE network.
        //
        // Instead we attempt to decode the data and, if the body is empty or
        // the JSON is just `{}`, we return a default-initialised model.  This
        // keeps the app in the "connected to ICE WiFi" state and avoids the
        // spurious wifi.sncf requests.
        let dataToDecade = data.isEmpty ? Data("{}".utf8) : data
        let responseText = String(data: dataToDecade, encoding: .utf8) ?? ""
        logger.log(.network, "Response \(label)", detail: responseText.count > 200 ? String(responseText.prefix(200)) + "…" : responseText)

        do {
            return try decoder.decode(T.self, from: dataToDecade)
        } catch {
            logger.log(.networkError, "Fehler beim Parsen von \(label)", detail: error.localizedDescription)
            throw error
        }
    }
}
