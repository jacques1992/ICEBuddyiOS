import Foundation
import Combine

/// View model that drives the main UI.
///
/// **Connection logic (bug fix)**
/// The previous implementation required the `connection` field in the ICE
/// portal status response to be `true` before marking the train as connected.
/// When the portal returned an empty body (0 KB / HTTP 200) that field was
/// absent, the model decoded to `nil`, and the app displayed "nicht verbunden"
/// before falling back to unreachable `wifi.sncf` endpoints.
///
/// The corrected logic: the user is considered "connected to ICE WiFi" as long
/// as the `iceportal.de` host is reachable and returns HTTP 200, regardless of
/// whether the JSON body contains the `connection` field.  The optional
/// `connection` field is displayed as supplementary information ("Internetzugang
/// verfügbar") rather than as the gate for the whole connected state.
@MainActor
final class TrainViewModel: ObservableObject {

    // MARK: - Published state

    @Published var status: TrainStatus?
    @Published var trip: TripInfo?
    @Published var isConnectedToICE: Bool = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    // MARK: - Private

    private let service: ICEPortalService
    private let logger: DebugLogger
    private var refreshTask: Task<Void, Never>?
    private let refreshInterval: TimeInterval = 10

    // MARK: - Init

    init(service: ICEPortalService = .init(), logger: DebugLogger = .shared) {
        self.service = service
        self.logger = logger
    }

    // MARK: - Public

    func startRefreshing() {
        refreshTask?.cancel()
        refreshTask = Task {
            while !Task.isCancelled {
                await loadLiveData()
                try? await Task.sleep(nanoseconds: UInt64(refreshInterval * 1_000_000_000))
            }
        }
    }

    func stopRefreshing() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    // MARK: - Data loading

    func loadLiveData() async {
        logger.log(.viewModel, "Lade Live-Daten…")
        isLoading = true
        defer { isLoading = false }

        // Fetch status and trip in parallel.
        async let statusResult: TrainStatus? = fetchStatus()
        async let tripResult: TripInfo?      = fetchTrip()

        let (fetchedStatus, fetchedTrip) = await (statusResult, tripResult)

        status = fetchedStatus
        trip   = fetchedTrip

        // --- KEY FIX ---
        // Being "connected to ICE" means the portal responded with HTTP 200.
        // A nil `connection` field or `connection == false` only means the train
        // has no uplink to the internet – the local ICE portal is still usable.
        if fetchedStatus != nil {
            isConnectedToICE = true
            errorMessage = nil
        } else {
            isConnectedToICE = false
            logger.log(.networkWarning, "Kein Status – nicht verbunden")
        }

        if fetchedTrip == nil {
            logger.log(.networkWarning, "Keine Trip-Daten empfangen")
        }
    }

    // MARK: - Private helpers

    private func fetchStatus() async -> TrainStatus? {
        do {
            return try await service.fetchStatus()
        } catch {
            // fetchStatus already logged the error via ICEPortalService
            return nil
        }
    }

    private func fetchTrip() async -> TripInfo? {
        do {
            let response = try await service.fetchTrip()
            return response.trip
        } catch {
            return nil
        }
    }
}
