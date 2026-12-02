import Foundation
import CoreLocation
import AppKit

struct Place: Codable, Identifiable, Equatable {
    var id: String { "\(name)|\(latitude)|\(longitude)" }
    let name: String
    let latitude: Double
    let longitude: Double
}

/// Effective location = manually chosen place if set, else Core Location, else none.
/// There is deliberately no hidden default: without a location the UI asks for one.
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var gps: CLLocationCoordinate2D?
    @Published private(set) var manual: Place?
    @Published private(set) var auth: CLAuthorizationStatus
    @Published private(set) var gpsName: String?        // "València, Spain", from reverse geocoding
    @Published private(set) var lastError: String?
    @Published private(set) var servicesOff = false
    /// Bumps whenever the effective location changes meaningfully, so models can reset.
    @Published private(set) var revision = 0

    private let manager = CLLocationManager()
    private let manualKey = "manualPlace"
    private var namedAt: CLLocationCoordinate2D?        // where gpsName was looked up
    private var naming = false

    override init() {
        auth = manager.authorizationStatus
        super.init()
        if let d = UserDefaults.standard.data(forKey: manualKey),
           let p = try? JSONDecoder().decode(Place.self, from: d) { manual = p }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        startGPS()
    }

    // MARK: effective location

    var hasLocation: Bool { manual != nil || gps != nil }
    var coordinate: CLLocationCoordinate2D {
        if let m = manual { return CLLocationCoordinate2D(latitude: m.latitude, longitude: m.longitude) }
        return gps ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
    }
    var label: String { manual?.name ?? gpsName ?? (gps != nil ? "Current location" : "No location") }
    var isDenied: Bool { auth == .denied || auth == .restricted }
    var isAuthorized: Bool { auth == .authorizedAlways }

    // MARK: actions

    func setManual(_ p: Place) {
        manual = p
        UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: manualKey)
        revision += 1
    }

    /// Drop the manual place and go back to the device location.
    func useGPS() {
        manual = nil
        UserDefaults.standard.removeObject(forKey: manualKey)
        revision += 1
        startGPS()
    }

    func startGPS() {
        refreshServicesFlag()
        if auth == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
    }

    private func refreshServicesFlag() {
        // Query off the main thread: this call can block.
        DispatchQueue.global().async {
            let enabled = CLLocationManager.locationServicesEnabled()
            DispatchQueue.main.async { self.servicesOff = !enabled }
        }
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        DispatchQueue.main.async {
            self.auth = m.authorizationStatus
            if self.isAuthorized { m.startUpdatingLocation() }
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let l = locs.last else { return }
        DispatchQueue.main.async {
            let moved = self.gps.map {
                Geo.distance($0.latitude, $0.longitude, l.coordinate.latitude, l.coordinate.longitude) > 1
            } ?? true
            self.gps = l.coordinate
            self.lastError = nil
            if moved && self.manual == nil { self.revision += 1 }
            self.nameIfNeeded(l)
        }
    }

    /// Looks up "City, Country" for the device position: once, then again only after a move of 5 km or more.
    private func nameIfNeeded(_ l: CLLocation) {
        guard !naming else { return }
        if let at = namedAt,
           Geo.distance(at.latitude, at.longitude, l.coordinate.latitude, l.coordinate.longitude) < 5 { return }
        naming = true
        CLGeocoder().reverseGeocodeLocation(l) { marks, _ in
            DispatchQueue.main.async {
                self.naming = false
                guard let m = marks?.first else { return }
                var seen = Set<String>()
                let parts = [m.locality ?? m.subAdministrativeArea ?? m.administrativeArea, m.country]
                let name = parts.compactMap { $0 }.filter { seen.insert($0).inserted }.joined(separator: ", ")
                if !name.isEmpty { self.gpsName = name; self.namedAt = l.coordinate }
            }
        }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.lastError = error.localizedDescription }
    }
}
