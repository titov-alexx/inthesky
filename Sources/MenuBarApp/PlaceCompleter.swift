import Foundation
import MapKit

/// Search-as-you-type for places, using Apple's MapKit completer (no API key).
@MainActor
final class PlaceCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let completion: MKLocalSearchCompletion
    }

    @Published private(set) var suggestions: [Suggestion] = []
    @Published private(set) var noMatches = false
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address]       // cities, regions, streets
    }

    /// Call on every keystroke.
    func update(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else {
            completer.cancel()
            suggestions = []; noMatches = false
            return
        }
        completer.queryFragment = q
    }

    func clear() { completer.cancel(); suggestions = []; noMatches = false }

    /// Turns a suggestion into coordinates.
    func resolve(_ s: Suggestion) async -> Place? {
        let request = MKLocalSearch.Request(completion: s.completion)
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first,
              let loc = item.placemark.location else { return nil }
        let name = s.subtitle.isEmpty || s.title.contains(s.subtitle) ? s.title : "\(s.title), \(s.subtitle)"
        return Place(name: name, latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let items = completer.results.prefix(6).map { Suggestion(title: $0.title, subtitle: $0.subtitle, completion: $0) }
        Task { @MainActor in
            self.suggestions = items
            self.noMatches = items.isEmpty
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in self.suggestions = []; self.noMatches = true }
    }
}
