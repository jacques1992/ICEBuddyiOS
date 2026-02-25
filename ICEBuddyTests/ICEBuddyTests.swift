import XCTest
@testable import ICEBuddy

final class ICEBuddyTests: XCTestCase {

    // MARK: - ICEPortalService Tests

    /// When the ICE portal returns HTTP 200 with an empty body, the service
    /// should succeed (not throw) and return a default TrainStatus rather than
    /// treating it as an error.  This is the core regression case from the
    /// bug report where the portal returned 0-byte responses.
    func testFetchStatus_emptyBody_returnsDefaultStatus() async throws {
        let session = MockURLSession(data: Data(), statusCode: 200)
        let logger  = DebugLogger.shared
        let service = ICEPortalService(session: session.urlSession, logger: logger)

        let status = try await service.fetchStatus()

        // An empty body decodes to a TrainStatus with all-nil fields.
        // Crucially, this must NOT throw – the network call is considered
        // successful as long as we got HTTP 200.
        XCTAssertNil(status.trainType)
        XCTAssertNil(status.speed)
        XCTAssertFalse(status.hasTrainData)
    }

    /// When the portal returns a proper JSON status body, all fields decode.
    func testFetchStatus_validBody_decodesCorrectly() async throws {
        let json = """
        {
            "connection": true,
            "internet": "HIGH",
            "speed": 180.0,
            "trainType": "ICE",
            "trainName": "ICE 374",
            "tzn": "Tz804"
        }
        """.data(using: .utf8)!

        let session = MockURLSession(data: json, statusCode: 200)
        let service = ICEPortalService(session: session.urlSession, logger: .shared)

        let status = try await service.fetchStatus()

        XCTAssertEqual(status.trainType, "ICE")
        XCTAssertEqual(status.speed, 180.0)
        XCTAssertEqual(status.trainName, "ICE 374")
        XCTAssertEqual(status.internet, "HIGH")
        XCTAssertTrue(status.hasTrainData)
    }

    /// Non-200 HTTP responses should throw, not silently succeed.
    func testFetchStatus_non200_throws() async {
        let session = MockURLSession(data: Data(), statusCode: 503)
        let service = ICEPortalService(session: session.urlSession, logger: .shared)

        do {
            _ = try await service.fetchStatus()
            XCTFail("Expected an error to be thrown for HTTP 503")
        } catch {
            // Expected
        }
    }

    // MARK: - TrainViewModel Tests

    /// After a successful (even empty-body) status fetch the ViewModel must
    /// set isConnectedToICE = true.  Previously this was false when the body
    /// decoded to all-nil fields, which caused the spurious wifi.sncf fallback.
    @MainActor
    func testViewModel_emptyStatusResponse_isConnectedToICE() async {
        let session = MockURLSession(data: Data(), statusCode: 200)
        let service = ICEPortalService(session: session.urlSession, logger: .shared)
        let viewModel = TrainViewModel(service: service, logger: .shared)

        await viewModel.loadLiveData()

        XCTAssertTrue(
            viewModel.isConnectedToICE,
            "App should report connected-to-ICE when iceportal.de returns HTTP 200, " +
            "even if the response body is empty."
        )
    }

    /// When the portal is completely unreachable (network error), the ViewModel
    /// must NOT set isConnectedToICE.
    @MainActor
    func testViewModel_networkError_notConnected() async {
        let session = MockURLSession(error: URLError(.cannotFindHost))
        let service = ICEPortalService(session: session.urlSession, logger: .shared)
        let viewModel = TrainViewModel(service: service, logger: .shared)

        await viewModel.loadLiveData()

        XCTAssertFalse(viewModel.isConnectedToICE)
    }

    // MARK: - TrainStatus.hasTrainData Tests

    func testHasTrainData_allNil_returnsFalse() {
        let status = TrainStatus(
            connection: nil, serviceLevel: nil, internet: nil, speed: nil,
            trainType: nil, tzn: nil, series: nil, latitude: nil, longitude: nil,
            serverTime: nil, wagonClass: nil, navigationChange: nil, trainName: nil
        )
        XCTAssertFalse(status.hasTrainData)
    }

    func testHasTrainData_withTrainType_returnsTrue() {
        let status = TrainStatus(
            connection: nil, serviceLevel: nil, internet: nil, speed: nil,
            trainType: "ICE", tzn: nil, series: nil, latitude: nil, longitude: nil,
            serverTime: nil, wagonClass: nil, navigationChange: nil, trainName: nil
        )
        XCTAssertTrue(status.hasTrainData)
    }
}

// MARK: - Mock URLSession

/// Minimal URLSession mock that returns predetermined data/error for any request.
final class MockURLSession {
    private let data: Data
    private let statusCode: Int
    private let error: Error?

    init(data: Data = Data(), statusCode: Int = 200) {
        self.data = data
        self.statusCode = statusCode
        self.error = nil
    }

    init(error: Error) {
        self.data = Data()
        self.statusCode = 0
        self.error = error
    }

    var urlSession: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        MockURLProtocol.handler = { [weak self] request in
            guard let self else { return (Data(), HTTPURLResponse()) }
            if let err = self.error { throw err }
            let url = request.url ?? URL(string: "https://iceportal.de")!
            let response = HTTPURLResponse(
                url: url,
                statusCode: self.statusCode,
                httpVersion: nil,
                headerFields: nil
            )!
            return (self.data, response)
        }
        return URLSession(configuration: config)
    }
}

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Data, URLResponse))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let handler = MockURLProtocol.handler else {
                client?.urlProtocolDidFinishLoading(self)
                return
            }
            let (data, response) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
