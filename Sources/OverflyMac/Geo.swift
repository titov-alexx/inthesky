import Foundation

enum Geo {
    static let earthKm = 6371.0
    static func rad(_ d: Double) -> Double { d * .pi / 180 }
    static func deg(_ r: Double) -> Double { r * 180 / .pi }

    /// Great-circle distance in km.
    static func distance(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1)
        let a = sin(dLat/2)*sin(dLat/2) + cos(rad(lat1))*cos(rad(lat2))*sin(dLon/2)*sin(dLon/2)
        return 2 * earthKm * asin(min(1, sqrt(a)))
    }

    /// Initial bearing in degrees [0, 360).
    static func bearing(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let dLon = rad(lon2 - lon1)
        let y = sin(dLon) * cos(rad(lat2))
        let x = cos(rad(lat1))*sin(rad(lat2)) - sin(rad(lat1))*cos(rad(lat2))*cos(dLon)
        return (deg(atan2(y, x)) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Elevation angle above the horizon, ignoring earth curvature (fine for < 100 km).
    static func elevation(distanceKm: Double, altitudeMeters: Double) -> Double {
        deg(atan2(altitudeMeters, distanceKm * 1000))
    }
}
