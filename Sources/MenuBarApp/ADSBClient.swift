import Foundation

protocol AircraftProvider {
    func aircraft(near lat: Double, lon: Double, radiusNM: Int) async throws -> [Aircraft]
}

enum ADSBError: LocalizedError {
    case rateLimited(String)
    case badStatus(String, Int)

    var errorDescription: String? {
        switch self {
        case .rateLimited(let name): return "\(name) is rate-limiting requests. Try again in a while."
        case .badStatus(let name, let code): return "\(name) returned an error (HTTP \(code))."
        }
    }
}

/// One readsb-compatible ADS-B API. adsb.fi and adsb.lol answer with the same JSON shape.
struct ADSBEndpoint {
    let name: String
    let nearURL: (Double, Double, Int) -> URL
    let hexURL: (String) -> URL

    /// adsb.fi open data: personal, non-commercial use, 1 request per second, attribution required.
    static let fi = ADSBEndpoint(
        name: "adsb.fi",
        nearURL: { URL(string: "https://opendata.adsb.fi/api/v3/lat/\($0)/lon/\($1)/dist/\($2)")! },
        hexURL: { URL(string: "https://opendata.adsb.fi/api/v2/hex/\($0)")! })

    /// adsb.lol: free, but currently capped at 500 requests per day, so it is the fallback.
    static let lol = ADSBEndpoint(
        name: "adsb.lol",
        nearURL: { URL(string: "https://api.adsb.lol/v2/point/\($0)/\($1)/\($2)")! },
        hexURL: { URL(string: "https://api.adsb.lol/v2/hex/\($0)")! })
}

/// Tries each endpoint in order and returns the first successful answer.
struct ADSBProvider: AircraftProvider {
    let endpoints: [ADSBEndpoint]

    static let standard = ADSBProvider(endpoints: [.fi, .lol])

    func aircraft(near lat: Double, lon: Double, radiusNM: Int) async throws -> [Aircraft] {
        try await firstSuccess { $0.nearURL(lat, lon, radiusNM) }
    }

    /// Look up one aircraft anywhere in coverage by ICAO hex. Empty array = not currently seen.
    func aircraft(hex: String) async throws -> [Aircraft] {
        try await firstSuccess { $0.hexURL(hex) }
    }

    private func firstSuccess(_ url: (ADSBEndpoint) -> URL) async throws -> [Aircraft] {
        var lastError: Error = URLError(.badServerResponse)
        for endpoint in endpoints {
            do {
                return try await fetch(url(endpoint), from: endpoint)
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    private func fetch(_ url: URL, from endpoint: ADSBEndpoint) async throws -> [Aircraft] {
        var req = URLRequest(url: url)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            throw code == 429 ? ADSBError.rateLimited(endpoint.name) : ADSBError.badStatus(endpoint.name, code)
        }
        return try JSONDecoder().decode(ADSBResponse.self, from: data).ac
    }
}
