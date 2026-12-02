import Foundation

@MainActor
final class SkyModel: ObservableObject {
    @Published var sightings: [Sighting] = []
    @Published var error: String?
    @Published var updated: Date?
    /// Scan radius around the user, in km. Options are in `SkyModel.radiusOptions`.
    @Published var radiusKm: Int = {
        let v = UserDefaults.standard.integer(forKey: "radiusKm")
        return SkyModel.radiusOptions.contains(v) ? v : 50
    }() {
        didSet { UserDefaults.standard.set(radiusKm, forKey: "radiusKm"); reset() }
    }
    static let radiusOptions = [25, 50, 100, 200]

    private let provider: AircraftProvider = ADSBProvider.standard
    private var task: Task<Void, Never>?
    private var locationProvider: (() -> (Double, Double)?)?

    private var active = false    // popover open: poll often. Closed: poll slowly, only to know whether anything is around.

    /// Start polling for the whole life of the app.
    func start(location: @escaping () -> (Double, Double)?) {
        guard task == nil else { return }
        locationProvider = location
        task = Task {
            while !Task.isCancelled {
                if let loc = location() {
                    await refresh(loc)
                    try? await Task.sleep(nanoseconds: (active ? 8 : 60) * 1_000_000_000)
                } else {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)      // waiting for a location
                }
            }
        }
    }

    /// The popover opened or closed: switch between fast and slow polling.
    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        if on, task != nil, let p = locationProvider { stop(); start(location: p) }   // refresh right away
    }

    /// Location changed: drop results for the old place.
    func reset() {
        sightings = []; updated = nil; error = nil
        if task != nil, let p = locationProvider { stop(); start(location: p) }   // refresh immediately
    }

    func stop() { task?.cancel(); task = nil }

    func refresh(_ loc: (Double, Double)) async {
        do {
            let list = try await provider.aircraft(near: loc.0, lon: loc.1, radiusNM: Int((Double(radiusKm) / 1.852).rounded(.up)))
            sightings = list.compactMap { ac -> Sighting? in
                guard let la = ac.lat, let lo = ac.lon, !ac.onGround else { return nil }
                let d = Geo.distance(loc.0, loc.1, la, lo)
                let altM = (ac.altBaro ?? 0) * 0.3048
                return Sighting(aircraft: ac, distanceKm: d,
                                bearing: Geo.bearing(loc.0, loc.1, la, lo),
                                elevation: Geo.elevation(distanceKm: d, altitudeMeters: altM))
            }.sorted { $0.distanceKm < $1.distanceKm }
            error = nil; updated = Date()
        } catch {
            // Closing the popover cancels the in-flight request; that is not an error.
            if Task.isCancelled || (error as? URLError)?.code == .cancelled || error is CancellationError { return }
            self.error = error.localizedDescription
        }
    }
}
