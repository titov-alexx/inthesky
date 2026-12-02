import Foundation

protocol AircraftProvider {
    func aircraft(near lat: Double, lon: Double, radiusNM: Int) async throws -> [Aircraft]
}

/// adsb.lol: free, keyless, readsb-style API.
struct ADSBLolProvider: AircraftProvider {
    func aircraft(near lat: Double, lon: Double, radiusNM: Int) async throws -> [Aircraft] {
        let url = URL(string: "https://api.adsb.lol/v2/point/\(lat)/\(lon)/\(radiusNM)")!
        var req = URLRequest(url: url)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(ADSBResponse.self, from: data).ac
    }
}

extension ADSBLolProvider {
    /// Look up one aircraft anywhere in coverage by ICAO hex. Empty array = not currently seen.
    func aircraft(hex: String) async throws -> [Aircraft] {
        let url = URL(string: "https://api.adsb.lol/v2/hex/\(hex)")!
        var req = URLRequest(url: url)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(ADSBResponse.self, from: data).ac
    }
}
