import Foundation

struct Airport: Decodable {
    let iataCode: String?
    let icaoCode: String?
    let municipality: String?
    let name: String?
    let latitude: Double
    let longitude: Double
    enum CodingKeys: String, CodingKey {
        case iataCode = "iata_code", icaoCode = "icao_code", municipality, name, latitude, longitude
    }
    var code: String { iataCode ?? icaoCode ?? "?" }
}

struct FlightRoute: Decodable {
    struct Airline: Decodable { let name: String?; let iata: String? }
    let callsignIata: String?
    let airline: Airline?
    let origin: Airport
    let destination: Airport
    enum CodingKeys: String, CodingKey { case callsignIata = "callsign_iata", airline, origin, destination }
}

struct AircraftInfo: Decodable {
    let type: String?
    let manufacturer: String?
    let registeredOwner: String?
    let registeredOwnerCountryName: String?
    let urlPhoto: String?
    let urlPhotoThumbnail: String?
    enum CodingKeys: String, CodingKey {
        case type, manufacturer
        case urlPhoto = "url_photo"
        case urlPhotoThumbnail = "url_photo_thumbnail"
        case registeredOwner = "registered_owner"
        case registeredOwnerCountryName = "registered_owner_country_name"
    }
}

struct AircraftPhoto {
    let url: URL
    let credit: String      // e.g. "Jane Doe / Planespotters.net"
    let link: URL?          // page to open for attribution
}

struct FlightDetails {
    var route: FlightRoute?
    var info: AircraftInfo?
    var photo: AircraftPhoto?
}

private struct PlanespottersResponse: Decodable {
    struct Img: Decodable { let src: String }
    struct Photo: Decodable {
        let thumbnailLarge: Img?
        let thumbnail: Img?
        let link: String?
        let photographer: String?
        enum CodingKeys: String, CodingKey { case thumbnailLarge = "thumbnail_large", thumbnail, link, photographer }
    }
    let photos: [Photo]
}

private struct RouteEnvelope: Decodable {
    struct Inner: Decodable { let flightroute: FlightRoute }
    let response: Inner
}
private struct AircraftEnvelope: Decodable {
    struct Inner: Decodable { let aircraft: AircraftInfo }
    let response: Inner
}

/// Looks up route (by callsign) and aircraft info (by ICAO hex) from adsbdb.com.
/// Results, including misses, are cached for the process lifetime to be kind to the free API.
/// Small counting semaphore so a full list of rows does not fire dozens of requests at once.
private actor Gate {
    private var free: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []
    init(_ n: Int) { free = n }
    func enter() async {
        if free > 0 { free -= 1 } else { await withCheckedContinuation { waiters.append($0) } }
    }
    func leave() {
        if waiters.isEmpty { free += 1 } else { waiters.removeFirst().resume() }
    }
}

extension FlightRoute {
    /// Straight-line progress origin -> destination, 0...1.
    func progress(for ac: Aircraft) -> Double? {
        guard let la = ac.lat, let lo = ac.lon else { return nil }
        let total = Geo.distance(origin.latitude, origin.longitude, destination.latitude, destination.longitude)
        guard total > 1 else { return nil }
        let remaining = Geo.distance(la, lo, destination.latitude, destination.longitude)
        return min(1, max(0, 1 - remaining / total))
    }
}

actor DetailsService {
    static let shared = DetailsService()
    private let gate = Gate(4)
    private var routes: [String: FlightRoute?] = [:]
    private var infos: [String: AircraftInfo?] = [:]

    /// Route + aircraft info only (no photo), for list rows. At most a few requests at a time.
    func brief(for ac: Aircraft) async -> FlightDetails {
        await gate.enter()
        async let r = route(callsign: ac.callsign)
        async let i = info(hex: ac.hex)
        let (route, info) = await (r, i)
        await gate.leave()
        return FlightDetails(route: route, info: info, photo: nil)
    }

    func details(for ac: Aircraft) async -> FlightDetails {
        async let r = route(callsign: ac.callsign)
        async let i = info(hex: ac.hex)
        let (route, info) = await (r, i)
        let photo = await photo(hex: ac.hex, fallback: info)
        return FlightDetails(route: route, info: info, photo: photo)
    }

    // MARK: photos

    private var photos: [String: AircraftPhoto?] = [:]

    /// Contact required by Planespotters in the User-Agent, injected at build time from APP_CONTACT
    /// (see scripts/generate.sh). Nil when not configured: Planespotters is then skipped.
    private static let contact: String? = {
        let v = (Bundle.main.object(forInfoDictionaryKey: "PlanespottersContact") as? String)?
            .trimmingCharacters(in: .whitespaces)
        guard let v, !v.isEmpty, !v.contains("$("), !v.contains("${") else { return nil }
        return v
    }()

    /// Planespotters first (best coverage); otherwise the adsbdb / airport-data.com photo.
    private func photo(hex: String, fallback info: AircraftInfo?) async -> AircraftPhoto? {
        if let cached = photos[hex] { return cached }
        var result = await planespottersPhoto(hex: hex)
        if result == nil, let u = (info?.urlPhoto ?? info?.urlPhotoThumbnail).flatMap(URL.init(string:)) {
            result = AircraftPhoto(url: u, credit: "airport-data.com", link: nil)
        }
        photos[hex] = .some(result)
        return result
    }

    private func planespottersPhoto(hex: String) async -> AircraftPhoto? {
        guard let contact = Self.contact,
              let url = URL(string:"https://api.planespotters.net/pub/photos/hex/\(hex)") else { return nil }
        var req = URLRequest(url: url)
        // Same shape as Planespotters' own example: "Name/1.0 (+https://example.com/contact)".
        req.setValue(AppInfo.userAgent("+\(contact)"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(PlanespottersResponse.self, from: data),
              let p = r.photos.first,
              let src = (p.thumbnailLarge ?? p.thumbnail)?.src, let img = URL(string: src) else { return nil }
        let who = p.photographer.map { "\($0) / Planespotters.net" } ?? "Planespotters.net"
        return AircraftPhoto(url: img, credit: who, link: p.link.flatMap(URL.init(string:)))
    }

    private func route(callsign: String) async -> FlightRoute? {
        guard !callsign.isEmpty else { return nil }
        if let cached = routes[callsign] { return cached }
        let v = await fetch("callsign/\(callsign)", RouteEnvelope.self)?.response.flightroute
        routes[callsign] = .some(v)
        return v
    }

    private func info(hex: String) async -> AircraftInfo? {
        if let cached = infos[hex] { return cached }
        let v = await fetch("aircraft/\(hex)", AircraftEnvelope.self)?.response.aircraft
        infos[hex] = .some(v)
        return v
    }

    private func fetch<T: Decodable>(_ path: String, _ type: T.Type) async -> T? {
        guard let url = URL(string: "https://api.adsbdb.com/v0/\(path)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        // Unknown aircraft/routes return a plain string, which fails decoding -> nil.
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
