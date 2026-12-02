import SwiftUI

@main
struct AppMain: App {
    @StateObject private var location = LocationService()
    @StateObject private var sky = SkyModel()
    @StateObject private var follow = FollowModel()
    @StateObject private var satellites = SatelliteModel()
    @StateObject private var reminders = ReminderService()

    init() { NSApplication.shared.setActivationPolicy(.accessory) }

    var body: some Scene {
        MenuBarExtra {
            ContentView(sky: sky, location: location, follow: follow, satellites: satellites, reminders: reminders)
        } label: {
            HStack(spacing: 0) {
                Image(systemName: follow.hex != nil ? (follow.aircraft?.phase ?? .cruising).symbol : "airplane")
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
    @State private var expandedID: String?     // only one aircraft card open at a time

    private var needsSetup: Bool { !location.hasLocation || changingLocation }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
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
                    .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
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
                .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
            }.padding(10)
            if needsSetup {
                Divider()
                LocationSetupView(location: location,
                                  onDone: location.hasLocation ? { changingLocation = false } : nil)
            } else {
            TabPicker(selection: $tab, items: [
                ("Aircraft", "airplane", Theme.green),
                ("Space", "moon.stars", Theme.violet),
            ])
            .padding(.horizontal, 14)
            if tab == 1 {
                SpaceView(model: satellites, location: location, reminders: reminders)
            } else {
            // The followed flight is marked in its row. Only when it is not among the nearby
            // aircraft (out of range, landed, no signal) does a compact strip keep it visible.
            if follow.hex != nil, !sky.sightings.prefix(30).contains(where: { follow.isFollowing($0.aircraft) }) {
                FollowStrip(follow: follow); Divider()
            }
            if let e = sky.error {
                Text(e).foregroundStyle(.red).padding(10)
            } else if sky.sightings.isEmpty {
                VStack(spacing: 16) {
                    RadarView()
                    Text("Scanning the sky above you…").font(.headline)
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
                            ForEach(ordered) { s in
                                Row(s: s, follow: follow,
                                    expanded: expandedID == s.id,
                                    onToggle: {
                                        let opening = expandedID != s.id
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { expandedID = opening ? s.id : nil }
                                        if opening {
                                            // After the previous card collapses, bring the new one into view.
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                                withAnimation { proxy.scrollTo(s.id, anchor: .top) }
                                            }
                                        }
                                    })
                                    .id(s.id)
                                Divider().opacity(0.5)
                            }
                        }
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: follow.hex)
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
                    .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }.buttonStyle(.link)
                    .onHover { inside in
                        if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                    }
            }.padding(10)
        }
        .frame(width: 470)
        .onAppear { sky.start { location.hasLocation ? (location.coordinate.latitude, location.coordinate.longitude) : nil } }
        .onDisappear { sky.stop() }
        .onChange(of: location.revision) { _ in sky.reset() }
        .onChange(of: location.hasLocation) { has in if has { changingLocation = false } }
    }
}

struct Row: View {
    let s: Sighting
    @ObservedObject var follow: FollowModel
    let expanded: Bool
    let onToggle: () -> Void
    @State private var hovering = false
    @State private var details: FlightDetails?
    @State private var fullLoaded = false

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
                            .help(s.aircraft.phase.label)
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
                        Text("\(s.compass) · \(Int(s.elevation))° up")
                    }
                    .font(.callout).foregroundStyle(.secondary)
                }
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.top, 5)
            }
            if !expanded {
                if let p = progress { FlightProgress(value: p, accent: isFollowed).padding(.top, 2) }
                if isFollowed { Text(follow.statusText).font(.callout).foregroundStyle(.secondary) }
            }
            if expanded { DetailView(aircraft: s.aircraft, details: details) }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .card(highlight: isFollowed, hovering: hovering || expanded)
        .pointerCursor(refresh: expanded)
        .onHover { hovering = $0 }
        .onTapGesture { onToggle() }
        // Route + model for every row, loaded as it appears. Unstructured so closing the
        // popover mid-request does not cache a cancelled lookup as a miss.
        .task(id: s.id) {
            guard details == nil else { return }
            let ac = s.aircraft
            details = await Task { await DetailsService.shared.brief(for: ac) }.value
        }
        .task(id: expanded) {
            guard expanded, !fullLoaded else { return }
            let ac = s.aircraft
            details = await Task { await DetailsService.shared.details(for: ac) }.value
            fullLoaded = true
        }
    }
}

struct DetailView: View {
    let aircraft: Aircraft
    let details: FlightDetails?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if details == nil {
                ProgressView().controlSize(.small)
            } else {
                if let ph = details?.photo { photo(ph) }
                if let r = details?.route {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(r.airline?.name ?? "Unknown airline")" + (r.callsignIata.map { " · \($0)" } ?? ""))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                        Text("\(r.origin.municipality ?? r.origin.code) → \(r.destination.municipality ?? r.destination.code)")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    Text("No route data for this callsign").font(.callout).foregroundStyle(.secondary)
                }
                HStack(spacing: 0) {
                    stat("Speed", aircraft.gs.map { "\(Int($0)) kt" })
                    stat("Altitude", aircraft.altBaro.map { "\(Int($0).formatted()) ft" } ?? (aircraft.onGround ? "Ground" : nil))
                    stat("Heading", aircraft.track.map { "\(Int($0))°" })
                }
                if let t = trip { Text(t).font(.callout).foregroundStyle(.secondary) }
                if let url = flightradarURL {
                    Link(destination: url) {
                        Label("Open in Flightradar24", systemImage: "arrow.up.right.square")
                            .font(.callout.weight(.medium))
                    }
                }
                if let o = details?.info?.registeredOwner {
                    Text("Operated by \(o)" + (details?.info?.registeredOwnerCountryName.map { " (\($0))" } ?? ""))
                        .font(.callout).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 10, weight: .medium)).tracking(0.6).foregroundStyle(.tertiary)
            Text(value ?? "–").font(.system(size: 14, weight: .medium, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func photo(_ ph: AircraftPhoto) -> some View {
        AsyncImage(url: ph.url) { phase in
            switch phase {
            case .success(let img): img.resizable().scaledToFill()
            case .failure: EmptyView()
            default: ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 150)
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

    /// Live flight page by callsign; the aircraft page by registration when there is no callsign.
    private var flightradarURL: URL? {
        if !aircraft.callsign.isEmpty {
            return URL(string: "https://www.flightradar24.com/\(aircraft.callsign.lowercased())")
        }
        if let r = aircraft.registration {
            return URL(string: "https://www.flightradar24.com/data/aircraft/\(r.lowercased())")
        }
        return nil
    }

    /// Distance left and a rough ETA from ground speed.
    private var trip: String? {
        guard let r = details?.route, let la = aircraft.lat, let lo = aircraft.lon else { return nil }
        let total = Geo.distance(r.origin.latitude, r.origin.longitude, r.destination.latitude, r.destination.longitude)
        guard total > 1 else { return nil }
        let remaining = Geo.distance(la, lo, r.destination.latitude, r.destination.longitude)
        var text = "\(Int(remaining)) km to go"
        if let g = aircraft.gs, g > 50 { text += " · ETA ~\(FollowModel.format(minutes: Int(remaining / (g * 1.852) * 60)))" }
        return text
    }
}

/// Compact one-line stand-in for the followed flight when it is not in the nearby list.
struct FollowStrip: View {
    @ObservedObject var follow: FollowModel

    private var name: String {
        if let r = follow.details?.route {
            return "\(r.callsignIata ?? follow.callsign) · \(r.origin.code) → \(r.destination.code)"
        }
        return follow.callsign.isEmpty ? (follow.hex ?? "").uppercased() : follow.callsign
    }

    @State private var expanded = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PinButton(following: true) { follow.unfollow() }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).bold()
                    Text(follow.status == .tracking ? "Out of range · " + follow.statusText : follow.statusText)
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if follow.aircraft != nil {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            if expanded, let ac = follow.aircraft {
                DetailView(aircraft: ac, details: follow.details)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .card(highlight: true, hovering: hovering)
        .pointerCursor(follow.aircraft != nil, refresh: expanded)
        .onHover { hovering = $0 }
        .onTapGesture {
            if follow.aircraft != nil { withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() } }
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
                Text("Visible passes · next 7 days (Starlink trains: 3 days)").font(.callout).foregroundStyle(.secondary).padding(10)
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
                    .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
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
            .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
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
        .onHover { inside in
            hovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}
