import SwiftUI

/// Shown when there is no usable location, or when the user wants to change it.
struct LocationSetupView: View {
    @ObservedObject var location: LocationService
    var onDone: (() -> Void)?        // non-nil when opened voluntarily (shows Cancel)

    @StateObject private var completer = PlaceCompleter()
    @State private var query = ""
    @State private var resolving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                Image(systemName: location.isDenied ? "location.slash.fill" : "location.fill")
                    .font(.system(size: 30)).foregroundStyle(.secondary)
                Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
                Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)       // wrap over as many lines as needed
            }
            .frame(maxWidth: .infinity).padding(.top, 8)

            if location.isDenied || location.servicesOff {
                Button("Open System Settings") { location.openSystemSettings() }
                    .frame(maxWidth: .infinity)
            }

            Divider()
            Text("Or set a place manually").font(.callout).foregroundStyle(.secondary)
            TextField("City or address", text: $query)
                .textFieldStyle(.roundedBorder)
                .onChange(of: query) { completer.update($0) }
                .onSubmit { if let first = completer.suggestions.first { pick(first) } }
            ForEach(completer.suggestions) { sug in
                Button { pick(sug) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                        Text(sug.title)
                        if !sug.subtitle.isEmpty { Text(sug.subtitle).foregroundStyle(.secondary) }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.vertical, 2)
                .pointerCursor()
            }
            if resolving { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            if completer.noMatches && query.trimmingCharacters(in: .whitespaces).count >= 2 {
                Text("No places found. Try a different spelling.").font(.callout).foregroundStyle(.secondary)
            }

            if location.manual != nil || onDone != nil {
                Divider()
                HStack {
                    if location.manual != nil {
                        Button("Use my device location") { location.useGPS(); if location.hasLocation { onDone?() } }
                    }
                    Spacer()
                    if let onDone { Button("Cancel", action: onDone) }
                }.font(.callout)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var title: String {
        if location.servicesOff { return "Location Services is off" }
        if location.isDenied { return "Location access is off" }
        if location.auth == .notDetermined { return "Allow location access" }
        return "Finding your location…"
    }

    private var message: String {
        if location.servicesOff {
            return "Location Services is switched off for this Mac. Turn it on in System Settings → Privacy & Security → Location Services, or pick a place below."
        }
        if location.isDenied {
            return "\(AppInfo.name) needs your location to show what is above you. Turn it on in System Settings → Privacy & Security → Location Services, or pick a place below."
        }
        if location.auth == .notDetermined {
            return "macOS should be asking for permission now. You can also pick a place below."
        }
        var m = "\(AppInfo.name) is allowed to use your location, but macOS hasn't returned a position yet. Macs without GPS work it out from nearby Wi-Fi, which can take a few seconds or fail indoors without Wi-Fi. You can also pick a place below."
        if let e = location.lastError { m += "\n\nmacOS said: \(e)" }
        return m
    }

    private func pick(_ sug: PlaceCompleter.Suggestion) {
        guard !resolving else { return }
        resolving = true
        Task {
            let place = await completer.resolve(sug)
            resolving = false
            if let place {
                location.setManual(place)
                completer.clear(); query = ""
                onDone?()
            }
        }
    }
}
