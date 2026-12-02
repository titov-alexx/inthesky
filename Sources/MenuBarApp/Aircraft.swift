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
    let baroRate: Double?    // vertical rate, ft/min (nil if not broadcast)
    let onGround: Bool

    var id: String { hex }
    var callsign: String { (flight ?? "").trimmingCharacters(in: .whitespaces) }

    enum CodingKeys: String, CodingKey {
        case hex, flight, track, gs, lat, lon
        case registration = "r", type = "t", altBaro = "alt_baro", baroRate = "baro_rate"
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
        baroRate = try c.decodeIfPresent(Double.self, forKey: .baroRate)
        // alt_baro is a number, or the string "ground"
        if let n = try? c.decodeIfPresent(Double.self, forKey: .altBaro) {
            altBaro = n; onGround = false
        } else {
            altBaro = nil; onGround = true
        }
    }
}

enum FlightPhase {
    case climbing, cruising, descending

    var symbol: String {
        switch self {
        case .climbing: return "airplane.departure"
        case .cruising: return "airplane"
        case .descending: return "airplane.arrival"
        }
    }
    var label: String {
        switch self {
        case .climbing: return "Climbing"
        case .cruising: return "Cruising"
        case .descending: return "Descending"
        }
    }
}

extension Aircraft {
    /// Climbing / descending beyond about 500 ft/min, otherwise cruising. On the ground counts as
    /// descending (landed). Aircraft that broadcast no vertical rate read as cruising.
    var phase: FlightPhase {
        if onGround { return .descending }
        guard let r = baroRate else { return .cruising }
        return r > 500 ? .climbing : (r < -500 ? .descending : .cruising)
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
