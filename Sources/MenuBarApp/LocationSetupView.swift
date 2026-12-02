import SwiftUI

/// Shown when there is no usable location, or when the user wants to change it.
struct LocationSetupView: View {
    @ObservedObject var location: LocationService
    var onDone: (() -> Void)?        // non-nil when opened voluntarily (shows Cancel)

    @State private var query = ""
    @State private var results: [Place] = []
    @State private var searching = false
    @State private var searched = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                Image(systemName: location.isDenied ? "location.slash.fill" : "location.fill")
                    .font(.system(size: 30)).foregroundStyle(.secondary)
                Text(title).font(.headline)
                Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.top, 8)

            if location.isDenied || location.servicesOff {
                Button("Open System Settings") { location.openSystemSettings() }
                    .frame(maxWidth: .infinity)
            }

            Divider()
            Text("Or set a place manually").font(.callout).foregroundStyle(.secondary)
            HStack {
                TextField("City or address", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await runSearch() } }
                Button("Search") { Task { await runSearch() } }
                    .disabled(query.trimmingCharacters(in: .whitespaces).count < 2 || searching)
            }
            if searching { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            ForEach(results) { p in
                Button {
                    location.setManual(p); onDone?()
                } label: {
                    Label(p.name, systemImage: "mappin.and.ellipse").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain).padding(.vertical, 2)
                .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
            }
            if searched && results.isEmpty && !searching {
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
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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

    private func runSearch() async {
        searching = true; searched = false
        results = await location.search(query)
        searching = false; searched = true
    }
}
