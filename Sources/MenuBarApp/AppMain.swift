import SwiftUI

@main
struct AppMain: App {
    @StateObject private var location: LocationService
    @StateObject private var sky: SkyModel
    @StateObject private var follow = FollowModel()
    @StateObject private var satellites = SatelliteModel()
    @StateObject private var reminders = ReminderService()

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        // Start polling at launch: the menu bar label never gets an onAppear, and the dot needs the data.
        let loc = LocationService(), sky = SkyModel()
        _location = StateObject(wrappedValue: loc)
        _sky = StateObject(wrappedValue: sky)
        sky.start { loc.hasLocation ? (loc.coordinate.latitude, loc.coordinate.longitude) : nil }
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView(sky: sky, location: location, follow: follow, satellites: satellites, reminders: reminders)
        } label: {
            HStack(spacing: 0) {
                Image(nsImage: MenuIcon.image(symbol: follow.hex != nil ? (follow.aircraft?.phase ?? .cruising).symbol : "airplane",
                                              dot: follow.hex == nil && !sky.sightings.isEmpty))
                if let t = follow.labelText { Text("\u{2002}" + t) }   // en space: the menu bar ignores HStack spacing
            }
        }
        .menuBarExtraStyle(.window)
    }
}

struct ContentView: View {
    @ObservedObject var sky: SkyModel
    @ObservedObject var location: LocationService
    @ObservedObject var follow: FollowModel
    @ObservedObject var satellites: SatelliteModel
    @ObservedObject var reminders: ReminderService
    @State private var tab = 0
    @State private var changingLocation = false
    @State private var openID: String?         // aircraft whose detail screen is open
    @State private var lastOpen: Sighting?     // its last known position, kept if it leaves the radius
    @State private var returnID: String?       // row to scroll back to when the list returns
    @State private var showAll = false         // the list starts at the three closest flights

    /// The followed flight shows above the list when it left the radius (or the 30-row cap).
    private var stripShown: Bool {
        follow.hex != nil && !sky.sightings.prefix(30).contains(where: { follow.isFollowing($0.aircraft) })
    }

    private func moreLabel(hidden: Int) -> String { hidden == 1 ? "Show 1 more flight" : "Show \(hidden) more flights" }

    /// Collapsed, the screen holds three rows in all, the followed flight included.
    private var collapsedCount: Int { stripShown ? 2 : 3 }

    private var needsSetup: Bool { !location.hasLocation || changingLocation }

    /// The open flight, live while it is in range; the followed flight's feed or the last snapshot after that.
    private var openSighting: (sighting: Sighting, outOfRange: Bool)? {
        guard let id = openID else { return nil }
        if let s = sky.sightings.first(where: { $0.id == id }) { return (s, false) }
        if follow.hex == id, let s = FollowStrip.sighting(follow: follow, location: location) { return (s, true) }
        if let s = lastOpen { return (s, true) }
        return nil
    }

    private var inDetail: Bool { tab == 0 && !needsSetup && openSighting != nil }

    private func open(_ s: Sighting) {
        lastOpen = s
        withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) { openID = s.id }
    }

    private func close() {
        returnID = openID
        withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) { openID = nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let d = openSighting, inDetail {
                HStack {
                    Button(action: close) {
                        Label("Back", systemImage: "chevron.left").font(.callout.weight(.medium))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .pointerCursor()
                    Spacer()
                    PinButton(following: follow.isFollowing(d.sighting.aircraft)) {
                        if follow.isFollowing(d.sighting.aircraft) { follow.unfollow() }
                        else { follow.follow(d.sighting.aircraft, details: nil) }
                    }
                }.padding(10)
            } else {
            HStack {
                Text("In The Sky").font(.system(.headline, design: .rounded))
                if tab == 0, !sky.sightings.isEmpty, !needsSetup {
                    HStack(spacing: 5) {
                        LiveDot()
                        Text(min(sky.sightings.count, 30) == 1 ? "1 flight" : "\(min(sky.sightings.count, 30)) flights").font(.callout).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 6)
                }
                Spacer()
                if tab == 0, !needsSetup {
                    Menu {
                        Picker("Scan radius", selection: $sky.radiusKm) {
                            ForEach(SkyModel.radiusOptions, id: \.self) { Text("\($0) km").tag($0) }
                        }.pickerStyle(.inline)
                    } label: {
                        Label("\(sky.radiusKm) km", systemImage: "scope").font(.callout)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .foregroundStyle(.secondary)
                    .help("Scan radius around your location")
                    .pointerCursor()
                    .padding(.trailing, 6)
                }
                Button {
                    changingLocation = true
                } label: {
                    Label(location.label, systemImage: location.manual != nil ? "mappin" : (location.hasLocation ? "location.fill" : "location.slash"))
                        .font(.callout).lineLimit(1)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help("Change location")
                .pointerCursor()
            }.padding(10)
            }
            if needsSetup {
                Divider()
                LocationSetupView(location: location,
                                  onDone: location.hasLocation ? { changingLocation = false } : nil)
            } else {
            if !inDetail {
                TabPicker(selection: $tab, items: [
                    ("Aircraft", "airplane", Theme.green),
                    ("Space", "moon.stars", Theme.violet),
                ])
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }
            if tab == 1 {
                SpaceView(model: satellites, location: location, reminders: reminders)
            } else if let d = openSighting {
                AircraftDetailScreen(s: d.sighting, outOfRange: d.outOfRange, follow: follow)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
            // The followed flight is marked in its row. Only when it is not among the nearby
            // aircraft (out of range, landed, no signal) does a compact strip keep it visible.
            if stripShown {
                FollowStrip(follow: follow, location: location, onOpen: open); Divider()
            }
            if let e = sky.error {
                Text(e).foregroundStyle(.red).padding(10)
            } else if sky.sightings.isEmpty {
                VStack(spacing: 16) {
                    RadarView()
                    Text("Scanning the sky…").font(.headline)
                    Text(sky.updated == nil ? "Looking for aircraft nearby" : "No aircraft in range right now. Checking again every few seconds.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
            } else {
                ScrollViewReader { proxy in
                    FittingScroll {
                        VStack(spacing: 0) {
                            // The followed flight always sits on top.
                            let visible = Array(sky.sightings.prefix(30))
                            let ordered = visible.filter { follow.isFollowing($0.aircraft) } + visible.filter { !follow.isFollowing($0.aircraft) }
                            ForEach(showAll ? ordered : Array(ordered.prefix(collapsedCount))) { s in
                                Row(s: s, follow: follow, onOpen: { open(s) })
                                    .id(s.id)
                                Divider().opacity(0.5)
                            }
                            if ordered.count > collapsedCount {
                                Button {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) { showAll.toggle() }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(showAll ? "Show fewer" : moreLabel(hidden: ordered.count - collapsedCount))
                                        Image(systemName: showAll ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold))
                                    }
                                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .pointerCursor()
                            }
                        }
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: follow.hex)
                    }
                    .onAppear {
                        // Coming back from a detail screen: put the row you opened back in view.
                        guard let id = returnID else { return }
                        returnID = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
            }
            }
            Divider()
            HStack {
                if let u = sky.updated { Text("Updated \(u.formatted(date: .omitted, time: .standard))").font(.callout).foregroundStyle(.secondary) }
                // adsb.fi asks for a credit with a link to its home page.
                Link("Data: adsb.fi", destination: URL(string: "https://adsb.fi")!)
                    .font(.callout).foregroundStyle(.secondary)
                    .pointerCursor()
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }.buttonStyle(.link)
                    .pointerCursor()
            }.padding(10)
        }
        .frame(width: 470)
        .clipped()
        .background(Color.black.opacity(0.15))    // a touch darker than the system material
        .onAppear {
            sky.start { location.hasLocation ? (location.coordinate.latitude, location.coordinate.longitude) : nil }
            sky.setActive(true)
        }
        .onDisappear { sky.setActive(false); showAll = false }
        .onChange(of: location.revision) { _ in sky.reset() }
        .onChange(of: location.hasLocation) { has in if has { changingLocation = false } }
    }
}

struct Row: View {
    let s: Sighting
    @ObservedObject var follow: FollowModel
    let onOpen: () -> Void
    var outOfRange = false           // the followed flight, shown above the list because it left the radius
    @State private var hovering = false
    @State private var details: FlightDetails?

    private var isFollowed: Bool { follow.isFollowing(s.aircraft) }

    private var route: FlightRoute? { details?.route ?? (isFollowed ? follow.details?.route : nil) }

    /// "Boeing 737 MAX 8" once known, the ICAO type code ("B38M") until then.
    private var modelText: String? {
        if let i = details?.info {
            let t = [i.manufacturer, i.type].compactMap { $0 }.joined(separator: " ")
            if !t.isEmpty { return t }
        }
        return s.aircraft.type
    }

    private var progress: Double? { isFollowed ? follow.progress : route?.progress(for: s.aircraft) }

    private var callsignText: String { s.aircraft.callsign.isEmpty ? s.aircraft.hex.uppercased() : s.aircraft.callsign }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: s.aircraft.phase.symbol)
                            .font(.system(size: 14)).foregroundStyle(s.aircraft.phase.tint)
                            .overlay(alignment: .bottomTrailing) {
                                Circle().fill(s.aircraft.statusColor).frame(width: 7, height: 7).offset(x: 3, y: 3)
                            }
                            .padding(.trailing, 2)
                            .help(s.aircraft.statusLabel)
                        if let r = route {
                            Text("\(r.origin.code) → \(r.destination.code)")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                        } else {
                            Text(callsignText).font(.system(size: 17, weight: .semibold, design: .rounded))
                        }
                        PinButton(following: isFollowed) {
                            if isFollowed { follow.unfollow() }
                            else { follow.follow(s.aircraft, details: details) }
                        }
                    }
                    HStack(spacing: 6) {
                        if route != nil { Text(callsignText).font(.system(size: 12, design: .monospaced)) }
                        if let reg = s.aircraft.registration { Text(reg).font(.system(size: 12, design: .monospaced)) }
                    }
                    .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if let m = modelText { Text(m).font(.callout).lineLimit(1) }
                    HStack(spacing: 4) {
                        Image(systemName: "location.north.fill")
                            .rotationEffect(.degrees(s.bearing)).font(.system(size: 10))
                        Text("\(s.distanceText) · \(s.compassName)")
                    }
                    .font(.callout).foregroundStyle(.secondary)
                }
            }
            if let p = progress { FlightProgress(value: p, accent: isFollowed).padding(.top, 2) }
            if isFollowed {
                Text(outOfRange && follow.status == .tracking ? "Out of range · " + follow.statusText : follow.statusText)
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .card(highlight: isFollowed, hovering: hovering)
        .pointerCursor()
        .onHover { hovering = $0 }
        .onTapGesture { onOpen() }
        // Route + model for every row, loaded as it appears. Unstructured so closing the
        // popover mid-request does not cache a cancelled lookup as a miss.
        .task(id: s.id) {
            guard details == nil else { return }
            let ac = s.aircraft
            details = await Task { await DetailsService.shared.brief(for: ac) }.value
        }
    }
}

/// Full-popover detail for one flight, opened from a row.
struct AircraftDetailScreen: View {
    let s: Sighting
    let outOfRange: Bool
    @ObservedObject var follow: FollowModel
    @State private var details: FlightDetails?

    private var ac: Aircraft { s.aircraft }
    private var isFollowed: Bool { follow.isFollowing(ac) }
    private var route: FlightRoute? { details?.route ?? (isFollowed ? follow.details?.route : nil) }
    private var progress: Double? { isFollowed ? follow.progress : route?.progress(for: ac) }

    private var callsignText: String { ac.callsign.isEmpty ? ac.hex.uppercased() : ac.callsign }

    private var modelText: String? {
        if let i = details?.info {
            let t = [i.manufacturer, i.type].compactMap { $0 }.joined(separator: " ")
            if !t.isEmpty { return t }
        }
        return ac.type
    }

    var body: some View {
        FittingScroll {
            VStack(alignment: .leading, spacing: 14) {
                title
                photoBlock
                routeBlock
                progressBlock
                HStack(spacing: 0) {
                    stat("Speed", ac.gs.map { "\(Int(($0 * 1.852).rounded())) km/h" })
                    stat("Altitude", ac.altBaro.map { "\(Int(($0 * 0.3048).rounded())) m" } ?? (ac.onGround ? "Ground" : nil))
                    stat("Heading", ac.track.map { "\(Int($0))°" })
                }
                HStack(spacing: 0) {
                    stat("Distance", "\(s.distanceText) away")
                    stat("Look", s.lookText)
                }
                if let o = details?.info?.registeredOwner {
                    Text("Operated by \(o)" + (details?.info?.registeredOwnerCountryName.map { " (\($0))" } ?? ""))
                        .font(.callout).foregroundStyle(.tertiary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(highlight: isFollowed)
        }
        .task(id: ac.id) {
            let a = ac
            details = await Task { await DetailsService.shared.details(for: a) }.value
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: ac.phase.symbol).font(.system(size: 18)).foregroundStyle(ac.phase.tint)
                Text(route.map { "\($0.origin.code) → \($0.destination.code)" } ?? callsignText)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
            }
            HStack(spacing: 6) {
                Circle().fill(ac.statusColor).frame(width: 8, height: 8)
                Text(ac.statusLabel).font(.callout.weight(.medium))
            }
            .padding(.top, 2)
            HStack(spacing: 8) {
                if route != nil { Text(callsignText) }
                if let reg = ac.registration { Text(reg) }
                if let m = modelText { Text(m).font(.callout) }
            }
            .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var photoBlock: some View {
        if details == nil {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cardFill)
                .frame(height: 190).overlay(ProgressView().controlSize(.small))
        } else if let ph = details?.photo {
            AsyncImage(url: ph.url) { phase in
                switch phase {
                case .success(let img): img.resizable().scaledToFill()
                case .failure: EmptyView()
                default: ProgressView().controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 190)
            .overlay(alignment: .bottomLeading) {
                // Credit sits on the photo itself instead of taking a line of its own.
                Group {
                    if let link = ph.link { Link("Photo: \(ph.credit)", destination: link) }
                    else { Text("Photo: \(ph.credit)") }
                }
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    @ViewBuilder private var routeBlock: some View {
        if let r = route {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(r.airline?.name ?? "Unknown airline")" + (r.callsignIata.map { " · \($0)" } ?? ""))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Text("\(r.origin.municipality ?? r.origin.code) → \(r.destination.municipality ?? r.destination.code)")
                    .font(.callout).foregroundStyle(.secondary)
            }
        } else if details != nil {
            Text("No route data for this callsign").font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var progressBlock: some View {
        if let r = route, let p = progress {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(r.origin.code).font(.system(size: 12, weight: .medium, design: .monospaced))
                    FlightProgress(value: p, accent: isFollowed)
                    Text(r.destination.code).font(.system(size: 12, weight: .medium, design: .monospaced))
                }
                if let t = trip(r) { Text(t).font(.callout).foregroundStyle(.secondary) }
            }
        }
    }

    private func stat(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 10, weight: .medium)).tracking(0.6).foregroundStyle(.tertiary)
            Text(value ?? "–").font(.system(size: 14, weight: .medium, design: .rounded)).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Distance left and a rough ETA from ground speed.
    private func trip(_ r: FlightRoute) -> String? {
        guard let la = ac.lat, let lo = ac.lon else { return nil }
        let remaining = Geo.distance(la, lo, r.destination.latitude, r.destination.longitude)
        var text = "\(Int(remaining)) km to go"
        if let g = ac.gs, g > 50 { text += " · ETA ~\(FollowModel.format(minutes: Int(remaining / (g * 1.852) * 60)))" }
        return (outOfRange ? "Out of range · " : "") + text
    }
}

/// The followed flight when it is not in the nearby list. Same row as the list uses, plus an
/// "Out of range" status line; a plain line only until the first position arrives.
struct FollowStrip: View {
    @ObservedObject var follow: FollowModel
    @ObservedObject var location: LocationService
    let onOpen: (Sighting) -> Void

    /// The followed aircraft as seen from the user's location, even when it is far away.
    static func sighting(follow: FollowModel, location: LocationService) -> Sighting? {
        guard let ac = follow.aircraft, let la = ac.lat, let lo = ac.lon else { return nil }
        let me = location.coordinate
        let d = Geo.distance(me.latitude, me.longitude, la, lo)
        return Sighting(aircraft: ac, distanceKm: d,
                        bearing: Geo.bearing(me.latitude, me.longitude, la, lo),
                        elevation: Geo.elevation(distanceKm: d, altitudeMeters: (ac.altBaro ?? 0) * 0.3048))
    }

    var body: some View {
        if let s = Self.sighting(follow: follow, location: location) {
            Row(s: s, follow: follow, onOpen: { onOpen(s) }, outOfRange: true)
        } else {
            HStack(spacing: 8) {
                PinButton(following: true) { follow.unfollow() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(follow.callsign.isEmpty ? (follow.hex ?? "").uppercased() : follow.callsign)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                    Text(follow.statusText).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .card(highlight: true)
        }
    }
}

struct SpaceView: View {
    @ObservedObject var model: SatelliteModel
    @ObservedObject var location: LocationService
    @ObservedObject var reminders: ReminderService

    private var lat: Double { location.coordinate.latitude }
    private var lon: Double { location.coordinate.longitude }

    var body: some View {
        FittingScroll {
            VStack(alignment: .leading, spacing: 0) {
                Text("Right now").font(.callout).foregroundStyle(.secondary).padding(10)
                TimelineView(.periodic(from: .now, by: 2)) { ctx in
                    VStack(spacing: 0) {
                        ForEach(SatelliteModel.targets) { t in
                            SatRow(target: t, state: model.state(t, lat: lat, lon: lon, at: ctx.date))
                            Divider().opacity(0.5)
                        }
                        // Starlink trains only show up here while they are above the horizon.
                        ForEach(model.trains) { t in
                            if let st = model.state(t, lat: lat, lon: lon, at: ctx.date), st.aboveHorizon {
                                SatRow(target: t, state: st)
                                Divider().opacity(0.5)
                            }
                        }
                    }
                }
                Text("Visible passes · next 7 days").font(.callout).foregroundStyle(.secondary).padding(10)
                if model.loading && model.passes.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text("Calculating passes…").font(.callout) }.padding(10)
                } else if let e = model.error, model.passes.isEmpty {
                    Text(e).foregroundStyle(.red).font(.callout).padding(10)
                } else if model.passes.isEmpty {
                    Text("No visible passes in the next 7 days. Satellites are only visible shortly after sunset or before sunrise, while still lit by the Sun.")
                        .font(.callout).foregroundStyle(.secondary).padding(10)
                } else {
                    if reminders.denied {
                        Text("Notifications are turned off for \(AppInfo.name). Enable them in System Settings → Notifications.")
                            .font(.callout).foregroundStyle(.orange).padding(.horizontal, 10).padding(.bottom, 6)
                    }
                    ForEach(model.passes.prefix(12)) { p in
                        PassRow(pass: p, reminders: reminders)
                        Divider()
                    }
                }
                if model.starlinkChecked && model.trains.isEmpty && !model.loading {
                    Label("No Starlink train in the sky right now. Satellites stay in a tight line only for a few days after a launch, then spread out.",
                          systemImage: "sparkles")
                        .font(.subheadline).foregroundStyle(.secondary).padding(10)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: "\(Int(lat * 10))/\(Int(lon * 10))") { await model.refresh(lat: lat, lon: lon) }
    }
}

private func compass(_ az: Double) -> String {
    let d = ["N","NE","E","SE","S","SW","W","NW"]
    return d[Int((az + 22.5).truncatingRemainder(dividingBy: 360) / 45)]
}

struct SatRow: View {
    let target: Target
    let state: SatState?
    @State private var expanded = false
    @State private var hovering = false
    @State private var info: SpaceInfo?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TargetIcon(symbol: target.symbol).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.name).font(.system(size: 15, weight: .semibold, design: .rounded))
                    if let s = state {
                        Text("\(Int(s.altitudeKm)) km · \(String(format: "%.1f", s.speedKmS)) km/s")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let s = state {
                    if s.aboveHorizon {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Look \(s.compass), \(Int(s.elevation))° up").font(.callout).bold()
                            Text(s.sunlit ? "In sunlight" : "In Earth's shadow").font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Below horizon").font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    ProgressView().controlSize(.small)
                }
                if target.wiki != nil {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            if expanded { details }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .card(hovering: hovering || expanded)
        .pointerCursor(target.wiki != nil, refresh: expanded)
        .onHover { inside in if target.wiki != nil { hovering = inside } }
        .onTapGesture {
            guard target.wiki != nil else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { expanded.toggle() }
        }
        .task(id: expanded) {
            guard expanded, info == nil, let w = target.wiki else { return }
            info = await Task { await SpaceInfoService.shared.info(for: w) }.value
        }
    }

    @ViewBuilder private var details: some View {
        if let info {
            if let url = info.image {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img): img.resizable().scaledToFill()
                    case .failure: EmptyView()
                    default: ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            if let t = info.text { Text(t).font(.callout).foregroundStyle(.secondary).lineLimit(5) }
            if let page = info.page {
                Link("Source: Wikipedia", destination: page)
                    .font(.system(size: 11))
                    .pointerCursor()
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

struct PassRow: View {
    let pass: Pass
    @ObservedObject var reminders: ReminderService
    private var on: Bool { reminders.isScheduled(pass) }
    private var past: Bool { pass.start.timeIntervalSinceNow < 0 }

    var body: some View {
        HStack {
            TargetIcon(symbol: pass.target.symbol).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(pass.target.name).bold()
                Text(pass.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                    .font(.callout)
                if let n = pass.note { Text(n).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(compass(pass.startAz)) → \(compass(pass.endAz)) · max \(Int(pass.maxElevation))°").font(.callout)
                Text("\(Int(pass.duration / 60)) min \(Int(pass.duration) % 60) s visible")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Button {
                Task { await reminders.toggle(pass) }
            } label: {
                Image(systemName: on ? "bell.fill" : "bell")
                    .foregroundStyle(on ? Color.primary : .secondary)
            }
            .buttonStyle(.borderless)
            .disabled(past)
            .help(on ? "Reminder set for 5 minutes before. Click to cancel." : "Remind me 5 minutes before")
            .pointerCursor()
        }.padding(.horizontal, 10).padding(.vertical, 6)
    }
}

/// Small pulsing green dot: data is live.
struct LiveDot: View {
    @State private var on = false
    var body: some View {
        Circle().fill(Theme.green).frame(width: 6, height: 6)
            .opacity(on ? 0.35 : 1)
            .task { withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { on = true } }
    }
}

/// Pin shown next to the callsign. Follows / unfollows without expanding the row.
struct PinButton: View {
    let following: Bool
    let action: () -> Void
    @State private var hovering = false
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            Image(systemName: following ? "pin.fill" : "pin")
                .font(.system(size: 12))
                .foregroundStyle(following ? Theme.green : (hovering ? Color.primary : Color.secondary.opacity(0.6)))
                .opacity(following && pulse ? 0.4 : 1)   // slow pulse = live
                .padding(4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(following ? "Unfollow this flight" : "Follow this flight")
        .task(id: following) {
            if following {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { pulse = false }
            }
        }
        .pointerCursor()
        .onHover { hovering = $0 }
    }
}

/// The menu bar draws a label as one image, so the plane and the "flights around" dot are composed into one.
/// Without the dot it stays a template (macOS colours it for any menu bar). With the dot it is a full-colour
/// image so the dot can be green; the plane is then drawn in the menu bar's text colour, picked at draw time.
enum MenuIcon {
    static func image(symbol: String, dot: Bool) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            ?? NSImage(size: NSSize(width: 16, height: 16))
        let d: CGFloat = 5, gap: CGFloat = 3
        let extra = dot ? d + gap : 0
        let img = NSImage(size: NSSize(width: glyph.size.width + extra, height: glyph.size.height), flipped: false) { rect in
            let planeRect = NSRect(x: extra, y: 0, width: glyph.size.width, height: glyph.size.height)
            if dot {
                NSColor(red: 0x2E / 255, green: 0xE5 / 255, blue: 0x6B / 255, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: 0, y: (rect.height - d) / 2, width: d, height: d)).fill()
                glyph.draw(in: planeRect)
                let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                (dark ? NSColor.white : NSColor.black).setFill()
                planeRect.fill(using: .sourceAtop)
            } else {
                NSColor.black.setFill()
                glyph.draw(in: planeRect)
            }
            return true
        }
        img.isTemplate = !dot
        return img
    }
}
