import Foundation

// MARK: - ICE Portal Status Response
// Corresponds to: GET https://iceportal.de/api1/rs/status

struct TrainStatus: Codable {
    let connection: Bool?
    let serviceLevel: String?
    let internet: String?
    let speed: Double?
    let trainType: String?
    let tzn: String?
    let series: String?
    let latitude: Double?
    let longitude: Double?
    let serverTime: Int?
    let wagonClass: String?
    let navigationChange: String?
    let trainName: String?

    /// Returns `true` when the status payload contains at least basic train data,
    /// even if the train's internet connection is unavailable.
    /// This prevents the app from treating an empty JSON body as "not connected".
    var hasTrainData: Bool {
        trainType != nil || tzn != nil || trainName != nil || speed != nil
    }
}
