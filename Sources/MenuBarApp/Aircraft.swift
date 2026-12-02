import Foundation

struct Aircraft: Identifiable, Decodable {
    let hex: String
    let flight: String?
    let registration: String?
    let type: String?
    let altBaro: Double?     // feet (nil if on ground)
    let gs: Double?          // knots
    let track: Double?       // degrees
    let lat: Double?
    let lon: Double?
    let onGround: Bool

    var id: String { hex }
    var callsign: String { (flight ?? "").trimmingCharacters(in: .whitespaces) }

    enum CodingKeys: String, CodingKey {
        case hex, flight, track, gs, lat, lon
        case registration = "r", type = "t", altBaro = "alt_baro"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hex = try c.decode(String.self, forKey: .hex)
        flight = try c.decodeIfPresent(String.self, forKey: .flight)
        registration = try c.decodeIfPresent(String.self, forKey: .registration)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        gs = try c.decodeIfPresent(Double.self, forKey: .gs)
        track = try c.decodeIfPresent(Double.self, forKey: .track)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lon = try c.decodeIfPresent(Double.self, forKey: .lon)
        // alt_baro is a number, or the string "ground"
        if let n = try? c.decodeIfPresent(Double.self, forKey: .altBaro) {
            altBaro = n; onGround = false
        } else {
            altBaro = nil; onGround = true
        }
    }
}

struct ADSBResponse: Decodable { let ac: [Aircraft] }

/// An aircraft positioned relative to the observer.
struct Sighting: Identifiable {
    let aircraft: Aircraft
    let distanceKm: Double
    let bearing: Double      // degrees from north
    let elevation: Double    // degrees above horizon
    var id: String { aircraft.id }

    var compass: String {
        let dirs = ["N","NE","E","SE","S","SW","W","NW"]
        return dirs[Int((bearing + 22.5).truncatingRemainder(dividingBy: 360) / 45)]
    }
}
