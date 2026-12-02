import Foundation

enum FollowStatus { case tracking, onGround, landed, lost }

/// Follows one flight by ICAO hex, independent of the "nearby" radius,
/// and keeps polling while the popover is closed so the menu bar label stays live.
@MainActor
final class FollowModel: ObservableObject {
    @Published var hex: String?
    @Published var callsign: String = ""
    @Published var aircraft: Aircraft?
    @Published var details: FlightDetails?
    @Published var status: FollowStatus = .tracking

    private var task: Task<Void, Never>?
    private var misses = 0
    private let provider = ADSBProvider.standard
    private let hexKey = "followedHex", callsignKey = "followedCallsign"

    init() {
        if let h = UserDefaults.standard.string(forKey: hexKey) {
            hex = h
            callsign = UserDefaults.standard.string(forKey: callsignKey) ?? ""
            startPolling()
        }
    }

    func isFollowing(_ ac: Aircraft) -> Bool { hex == ac.hex }

    func follow(_ ac: Aircraft, details: FlightDetails?) {
        hex = ac.hex
        callsign = ac.callsign
        aircraft = ac
        self.details = details
        status = .tracking
        misses = 0
        UserDefaults.standard.set(ac.hex, forKey: hexKey)
        UserDefaults.standard.set(ac.callsign, forKey: callsignKey)
        startPolling()
    }

    func unfollow() {
        task?.cancel(); task = nil
        hex = nil; aircraft = nil; details = nil; callsign = ""
        UserDefaults.standard.removeObject(forKey: hexKey)
        UserDefaults.standard.removeObject(forKey: callsignKey)
    }

    private func startPolling() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    private func poll() async {
        guard let hex else { return }
        let found = try? await provider.aircraft(hex: hex)
        if Task.isCancelled { return }
        guard let ac = found?.first else {
            if found != nil { misses += 1; if misses >= 4 && status != .landed { status = .lost } }
            return
        }
        misses = 0
        aircraft = ac
        if !ac.callsign.isEmpty { callsign = ac.callsign }
        if details?.route == nil || details?.info == nil {
            details = await DetailsService.shared.details(for: ac)
        }
        if ac.onGround {
            status = (remainingKm.map { $0 < 40 } ?? false) ? .landed : .onGround
        } else {
            status = .tracking
        }
    }

    // MARK: derived values

    var remainingKm: Double? {
        guard let a = aircraft, let la = a.lat, let lo = a.lon, let r = details?.route else { return nil }
        return Geo.distance(la, lo, r.destination.latitude, r.destination.longitude)
    }

    var totalKm: Double? {
        guard let r = details?.route else { return nil }
        return Geo.distance(r.origin.latitude, r.origin.longitude, r.destination.latitude, r.destination.longitude)
    }

    var progress: Double? {
        guard let rem = remainingKm, let tot = totalKm, tot > 1 else { return nil }
        return min(1, max(0, 1 - rem / tot))
    }

    var etaMinutes: Int? {
        guard status == .tracking, let rem = remainingKm, let g = aircraft?.gs, g > 50 else { return nil }
        return Int(rem / (g * 1.852) * 60)
    }

    /// One-line live status, shown under the followed flight's row (or in the strip when it left the list).
    var statusText: String {
        switch status {
        case .landed: return "Landed"
        case .lost: return "No signal for a while. It may be out of receiver coverage."
        case .onGround: return "On the ground"
        case .tracking:
            var parts: [String] = []
            if let rem = remainingKm { parts.append("\(Int(rem)) km to go") }
            if let m = etaMinutes { parts.append("ETA ~\(Self.format(minutes: m))") }
            return parts.isEmpty ? "Waiting for position…" : parts.joined(separator: " · ")
        }
    }

    static func format(minutes m: Int) -> String { m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m" }

    /// Text shown next to the plane icon in the menu bar. Nil when not following.
    /// Route ("LHR → TLV") when known, otherwise the callsign.
    var labelText: String? {
        guard hex != nil else { return nil }
        let name: String
        if let r = details?.route { name = "\(r.origin.code) → \(r.destination.code)" }
        else { name = callsign.isEmpty ? hex!.uppercased() : callsign }
        switch status {
        case .landed: return "\(name) · landed"
        case .lost: return "\(name) · no signal"
        case .onGround: return "\(name) · on ground"
        case .tracking:
            if let m = etaMinutes { return "\(name) · \(Self.format(minutes: m))" }
            return name
        }
    }
}
