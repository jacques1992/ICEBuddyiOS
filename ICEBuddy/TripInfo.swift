import Foundation

// MARK: - ICE Portal Trip Response
// Corresponds to: GET https://iceportal.de/api1/rs/tripInfo/trip

struct TripResponse: Codable {
    let trip: TripInfo?
}

struct TripInfo: Codable {
    let tripDate: String?
    let trainType: String?
    let vzn: String?
    let actualPosition: Int?
    let distanceFromLastStop: Int?
    let totalDistance: Int?
    let stopInfo: StopInfo?
    let stops: [Stop]?
}

struct StopInfo: Codable {
    let scheduledNext: String?
    let actualNext: String?
    let actualLast: String?
    let actualLastStarted: String?
    let finalStationEvaNr: String?
}

struct Stop: Codable, Identifiable {
    var id: String { station.evaNr ?? UUID().uuidString }

    let station: Station
    let timetable: Timetable?
    let track: Track?
    let info: StopDetailInfo?
    let delayReasons: [DelayReason]?
}

struct Station: Codable {
    let evaNr: String?
    let name: String?
    let code: String?
    let geocoordinates: GeoCoordinates?
}

struct GeoCoordinates: Codable {
    let latitude: Double?
    let longitude: Double?
}

struct Timetable: Codable {
    let scheduledArrivalTime: Int?
    let actualArrivalTime: Int?
    let showActualArrivalTime: Bool?
    let arrivalDelay: String?
    let scheduledDepartureTime: Int?
    let actualDepartureTime: Int?
    let showActualDepartureTime: Bool?
    let departureDelay: String?
}

struct Track: Codable {
    let scheduled: String?
    let actual: String?
}

struct StopDetailInfo: Codable {
    let status: String?
    let passed: Bool?
    let positionStatus: String?
    let distance: Int?
    let distanceFromStart: Int?
}

struct DelayReason: Codable {
    let code: String?
    let text: String?
}
