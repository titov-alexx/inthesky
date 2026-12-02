import Foundation
import SatelliteKit

struct Target: Identifiable, Sendable {
    let id: Int          // NORAD catalog number
    let name: String
    let symbol: String
    var wiki: String? = nil      // Wikipedia page title, for the photo and description
}

struct SatState {
    let azimuth: Double
    let elevation: Double
    let altitudeKm: Double
    let speedKmS: Double
    let sunlit: Bool
    var aboveHorizon: Bool { elevation > 0 }
    var compass: String {
        let d = ["N","NE","E","SE","S","SW","W","NW"]
        return d[Int((azimuth + 22.5).truncatingRemainder(dividingBy: 360) / 45)]
    }
}

struct Pass: Identifiable, Sendable {
    let id = UUID()
    let target: Target
    let start: Date, end: Date          // visible window
    let maxElevation: Double
    let startAz: Double, endAz: Double
    var note: String? = nil
    var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Satellite tracking: TLEs from CelesTrak (cached), SGP4 via SatelliteKit,
/// visibility = satellite above 10°, sunlit, and observer's sky dark (sun below -6°).
@MainActor
final class SatelliteModel: ObservableObject {
    nonisolated static let targets = [
        Target(id: 25544, name: "ISS", symbol: "custom.satellite", wiki: "International_Space_Station"),
        Target(id: 48274, name: "Tiangong", symbol: "dot.radiowaves.left.and.right", wiki: "Tiangong_space_station"),
        Target(id: 20580, name: "Hubble", symbol: "scope", wiki: "Hubble_Space_Telescope"),
    ]

    @Published var passes: [Pass] = []
    @Published var trains: [Target] = []
    @Published var starlinkChecked = false      // true once Starlink data was loaded (or cached)
    @Published var loading = false
    @Published var error: String?
    private var sats: [Int: Satellite] = [:]
    private var computedFor: (lat: Double, lon: Double, at: Date)?

    private let cacheKey = "tleCache", cacheDateKey = "tleCacheDate"
    nonisolated private static let earthRadiusKm = 6371.0

    func satellite(_ t: Target) -> Satellite? { sats[t.id] }

    /// Load TLEs and (re)compute passes if the location moved or the data is stale.
    func refresh(lat: Double, lon: Double) async {
        if let c = computedFor, Date().timeIntervalSince(c.at) < 1800,
           Geo.distance(lat, lon, c.lat, c.lon) < 10, !sats.isEmpty { return }
        loading = true
        defer { loading = false }
        await loadTLEs()
        guard !sats.isEmpty else { return }
        let starlinkText = await loadStarlinkText()
        let snapshot = sats
        let result = await Task.detached(priority: .utility) { () -> ([Pass], [(Target, Satellite)]) in
            let found = starlinkText.map { StarlinkTrains.find(in: $0) } ?? []
            var groups: [Group] = Self.targets.compactMap { t in
                snapshot[t.id].map { Group(target: t, satellites: [$0], note: nil, days: 7) }
            }
            groups += found.map { Group(target: $0.target, satellites: $0.sampled, note: $0.note, days: 3) }
            let passes = Self.predict(groups: groups, lat: lat, lon: lon)
            return (passes, found.map { ($0.target, $0.sampled[$0.sampled.count / 2]) })
        }.value
        passes = result.0
        trains = result.1.map(\.0)
        starlinkChecked = starlinkText != nil
        for (t, sat) in result.1 { sats[t.id] = sat }
        computedFor = (lat, lon, Date())
    }

    // MARK: TLE loading (CelesTrak asks for no more than one fetch per 2 hours)

    private func loadTLEs() async {
        var cache = (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: String]) ?? [:]
        let cachedAt = UserDefaults.standard.object(forKey: cacheDateKey) as? Date
        let stale = cachedAt.map { Date().timeIntervalSince($0) > 6 * 3600 } ?? true
        let missing = Self.targets.contains { cache[String($0.id)] == nil }
        if stale || missing {
            var fetched = false
            for t in Self.targets {
                if let text = await fetchTLE(t.id) { cache[String(t.id)] = text; fetched = true }
            }
            if fetched {
                UserDefaults.standard.set(cache, forKey: cacheKey)
                UserDefaults.standard.set(Date(), forKey: cacheDateKey)
                error = nil
            } else if cache.isEmpty {
                error = "Couldn't download satellite data."
            }
        }
        for t in Self.targets {
            guard let text = cache[String(t.id)],
                  let (l0, l1, l2) = preProcessTLEs(text).first,
                  let el = try? Elements(l0, l1, l2) else { continue }
            sats[t.id] = Satellite(withTLE: el)
        }
    }

    private func fetchTLE(_ id: Int) async -> String? {
        guard let url = URL(string: "https://celestrak.org/NORAD/elements/gp.php?CATNR=\(id)&FORMAT=TLE") else { return nil }
        var req = URLRequest(url: url)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let s = String(data: data, encoding: .utf8), s.contains("1 \(id)") else { return nil }
        return s
    }

    /// The whole Starlink group (~1.8 MB). Cached on disk for 6 hours.
    private func loadStarlinkText() async -> String? {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let file = dir?.appendingPathComponent("starlink.tle")
        if let file, let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
           let mod = attrs[.modificationDate] as? Date, Date().timeIntervalSince(mod) < 6 * 3600,
           let cached = try? String(contentsOf: file, encoding: .utf8) { return cached }
        var req = URLRequest(url: URL(string: "https://celestrak.org/NORAD/elements/gp.php?GROUP=starlink&FORMAT=tle")!)
        req.setValue(AppInfo.userAgent("personal hobby project"), forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 60
        if let (data, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let text = String(data: data, encoding: .utf8), text.contains("STARLINK") {
            if let file { try? text.write(to: file, atomically: true, encoding: .utf8) }
            return text
        }
        // Network failed: fall back to a stale cache rather than nothing.
        if let file { return try? String(contentsOf: file, encoding: .utf8) }
        return nil
    }

    // MARK: Live state

    func state(_ t: Target, lat: Double, lon: Double, at date: Date = Date()) -> SatState? {
        guard let sat = sats[t.id] else { return nil }
        return Self.state(sat, lat: lat, lon: lon, at: date)
    }

    nonisolated static func state(_ sat: Satellite, lat: Double, lon: Double, at date: Date) -> SatState? {
        let jd = date.julianDate
        guard let pos = try? sat.position(julianDays: jd),
              let vel = try? sat.velocity(julianDays: jd) else { return nil }
        let aed = topPosition(julianDays: jd, satCel: pos, obsLLA: LatLonAlt(lat, lon, 0))
        let r = sqrt(pos.x*pos.x + pos.y*pos.y + pos.z*pos.z)
        let speed = sqrt(vel.x*vel.x + vel.y*vel.y + vel.z*vel.z)
        return SatState(azimuth: aed.azim, elevation: aed.elev, altitudeKm: r - earthRadiusKm,
                        speedKmS: speed, sunlit: isSunlit(pos, jd: jd))
    }

    /// Cylindrical Earth-shadow test.
    nonisolated static func isSunlit(_ pos: Vector, jd: Double) -> Bool {
        let s = solarCel(julianDays: jd)
        let along = pos.x*s.x + pos.y*s.y + pos.z*s.z
        if along > 0 { return true }
        let px = pos.x - along*s.x, py = pos.y - along*s.y, pz = pos.z - along*s.z
        return sqrt(px*px + py*py + pz*pz) > earthRadiusKm
    }

    // MARK: Pass prediction

    struct Group: Sendable {
        let target: Target
        let satellites: [Satellite]
        let note: String?
        let days: Double
    }

    nonisolated static func predict(groups: [Group], lat: Double, lon: Double) -> [Pass] {
        let step: TimeInterval = 30, minVisibleEl = 10.0
        let start = Date()
        let obs = LatLonAlt(lat, lon, 0)
        var out: [Pass] = []

        func sunElevation(_ jd: Double) -> Double {
            let s = solarCel(julianDays: jd)
            let au = 1.496e8
            return topPosition(julianDays: jd, satCel: Vector(s.x*au, s.y*au, s.z*au), obsLLA: obs).elev
        }

        func visiblePasses(_ sat: Satellite, _ g: Group) -> [Pass] {
            var res: [Pass] = []
            var inPass = false
            var visStart: Date?, visEnd: Date?, startAz = 0.0, endAz = 0.0, maxEl = 0.0
            func finish() {
                if let a = visStart, let b = visEnd, b > a {
                    res.append(Pass(target: g.target, start: a, end: b, maxElevation: maxEl,
                                    startAz: startAz, endAz: endAz, note: g.note))
                }
                visStart = nil; visEnd = nil; maxEl = 0; inPass = false
            }
            var time = start
            while time.timeIntervalSince(start) < g.days * 86400 {
                let jd = time.julianDate
                if let pos = try? sat.position(julianDays: jd) {
                    let aed = topPosition(julianDays: jd, satCel: pos, obsLLA: obs)
                    if aed.elev > 0 {
                        inPass = true
                        if aed.elev >= minVisibleEl, sunElevation(jd) < -6, isSunlit(pos, jd: jd) {
                            if visStart == nil { visStart = time; startAz = aed.azim }
                            visEnd = time; endAz = aed.azim
                            maxEl = max(maxEl, aed.elev)
                        }
                    } else if inPass { finish() }
                }
                time = time.addingTimeInterval(step)
            }
            if inPass { finish() }
            return res
        }

        for g in groups {
            let all = g.satellites.flatMap { visiblePasses($0, g) }.sorted { $0.start < $1.start }
            // A train is several satellites a few minutes apart: merge their passes into one.
            var merged: [Pass] = []
            for p in all {
                if let last = merged.last, p.start <= last.end.addingTimeInterval(600) {
                    merged[merged.count - 1] = Pass(
                        target: last.target, start: last.start, end: max(last.end, p.end),
                        maxElevation: max(last.maxElevation, p.maxElevation),
                        startAz: last.startAz, endAz: p.end > last.end ? p.endAz : last.endAz, note: last.note)
                } else { merged.append(p) }
            }
            out += merged
        }
        return out.sorted { $0.start < $1.start }
    }
}

/// Finds compact "trains" among the newest Starlink launches.
enum StarlinkTrains {
    struct Found: Sendable { let target: Target; let sampled: [Satellite]; let note: String }

    /// Satellites from the same launch that are still bunched within `clusterDegrees` of arc.
    static func find(in text: String, recentLaunches: Int = 10, clusterDegrees: Double = 20,
                     minSize: Int = 8, now: Date = Date()) -> [Found] {
        let entries = preProcessTLEs(text)
        // International designator: line 1, columns 10-17, e.g. "26159AB " -> launch key "26159".
        var byLaunch: [String: [(String, String, String)]] = [:]
        for e in entries where e.1.count >= 17 {
            let key = String(e.1.dropFirst(9).prefix(5))
            byLaunch[key, default: []].append(e)
        }
        let newest = byLaunch.keys.sorted(by: >).prefix(recentLaunches)
        let jd = now.julianDate
        let cosLimit = cos(clusterDegrees * .pi / 180)
        var out: [Found] = []

        for key in newest {
            guard let tles = byLaunch[key], tles.count >= minSize else { continue }
            var sats: [Satellite] = []
            var units: [Vector] = []
            for t in tles {
                guard let el = try? Elements(t.0, t.1, t.2) else { continue }
                let sat = Satellite(withTLE: el)
                guard let p = try? sat.position(julianDays: jd) else { continue }
                let r = sqrt(p.x*p.x + p.y*p.y + p.z*p.z)
                sats.append(sat); units.append(Vector(p.x/r, p.y/r, p.z/r))
            }
            guard sats.count >= minSize else { continue }
            // Densest direction: use each satellite as a candidate centre.
            var best: [Int] = []
            for c in units.indices {
                let members = units.indices.filter { dot(units[$0], units[c]) > cosLimit }
                if members.count > best.count { best = members }
            }
            guard best.count >= minSize else { continue }
            let members = best.map { sats[$0] }
            let step = max(1, members.count / 5)
            let sampled = stride(from: 0, to: members.count, by: step).map { members[$0] }
            let id = "20\(key.prefix(2))-\(key.suffix(3))"
            out.append(Found(target: Target(id: -(Int(key) ?? 1), name: "Starlink train", symbol: "sparkles"),
                             sampled: sampled, note: "Launch \(id) · \(members.count) satellites"))
        }
        return out
    }

    private static func dot(_ a: Vector, _ b: Vector) -> Double { a.x*b.x + a.y*b.y + a.z*b.z }
}
