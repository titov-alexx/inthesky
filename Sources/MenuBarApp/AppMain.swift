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
                Text("Overhead").font(.headline)
                Spacer()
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
            Picker("", selection: $tab) {
                Label("Aircraft", systemImage: "airplane").tag(0)
                Label("Space", systemImage: "moon.stars").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 10).padding(.bottom, 8)
            Divider()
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
                            ForEach(sky.sightings.prefix(30)) { s in
                                Row(s: s, follow: follow,
                                    expanded: expandedID == s.id,
                                    onToggle: {
                                        let opening = expandedID != s.id
                                        withAnimation(.easeInOut(duration: 0.15)) { expandedID = opening ? s.id : nil }
                                        if opening {
                                            // After the previous card collapses, bring the new one into view.
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                                withAnimation { proxy.scrollTo(s.id, anchor: .top) }
                                            }
                                        }
                                    })
                                    .id(s.id)
                                Divider()
                            }
                        }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: s.aircraft.phase.symbol)
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .help(s.aircraft.phase.label)
                        Text(s.aircraft.callsign.isEmpty ? s.aircraft.hex.uppercased() : s.aircraft.callsign)
                            .font(.system(size: 15, design: .monospaced)).bold()
                        PinButton(following: isFollowed) {
                            if isFollowed { follow.unfollow() }
                            else { follow.follow(s.aircraft, details: details) }
                        }
                    }
                    if let r = route {
                        Text("\(r.origin.code) → \(r.destination.code)").font(.callout).bold()
                    } else if let reg = s.aircraft.registration {
                        Text(reg).font(.callout).foregroundStyle(.secondary)
                    }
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
                    .padding(.top, 4)
            }
            if !expanded {
                if let p = progress { ProgressView(value: p).controlSize(.small) }
                if isFollowed { Text(follow.statusText).font(.callout).foregroundStyle(.secondary) }
            }
            if expanded { DetailView(aircraft: s.aircraft, details: details) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(expanded ? Color.accentColor.opacity(0.14)
                             : isFollowed ? Color.accentColor.opacity(0.07)
                             : (hovering ? Color.primary.opacity(0.06) : Color.clear))
        .overlay(alignment: .leading) {
            if expanded { Rectangle().fill(Color.accentColor).frame(width: 3) }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            hovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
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
        VStack(alignment: .leading, spacing: 4) {
            if details == nil {
                ProgressView().controlSize(.small)
            } else {
                if let r = details?.route {
                    Text("\(r.airline?.name ?? "Unknown airline")" + (r.callsignIata.map { " · \($0)" } ?? ""))
                        .font(.callout).bold()
                    Text("\(r.origin.municipality ?? r.origin.code) → \(r.destination.municipality ?? r.destination.code)")
                        .font(.callout)
                    if let p = progress(r) {
                        ProgressView(value: p.fraction)
                        Text(p.text).font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    Text("No route data for this callsign").font(.callout).foregroundStyle(.secondary)
                }
                if let ph = details?.photo {
                    AsyncImage(url: ph.url) { phase in
                        switch phase {
                        case .success(let img): img.resizable().scaledToFill()
                        case .failure: EmptyView()
                        default: ProgressView().controlSize(.small)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    if let link = ph.link {
                        Link("Photo: \(ph.credit)", destination: link)
                            .font(.system(size: 11))
                            .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
                    } else {
                        Text("Photo: \(ph.credit)").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                if let i = details?.info {
                    Text([i.manufacturer, i.type].compactMap { $0 }.joined(separator: " "))
                        .font(.callout)
                    if let o = i.registeredOwner {
                        Text("Operated by \(o)" + (i.registeredOwnerCountryName.map { " (\($0))" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let g = aircraft.gs {
                    Text("Speed \(Int(g)) kt · heading \(Int(aircraft.track ?? 0))°")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Straight-line progress origin → destination and a rough ETA from ground speed.
    private func progress(_ r: FlightRoute) -> (fraction: Double, text: String)? {
        guard let la = aircraft.lat, let lo = aircraft.lon else { return nil }
        let total = Geo.distance(r.origin.latitude, r.origin.longitude, r.destination.latitude, r.destination.longitude)
        let remaining = Geo.distance(la, lo, r.destination.latitude, r.destination.longitude)
        guard total > 1 else { return nil }
        let frac = min(1, max(0, 1 - remaining / total))
        var text = "\(Int(remaining)) km to go"
        if let g = aircraft.gs, g > 50 {
            let mins = Int(remaining / (g * 1.852) * 60)
            text += " · ETA ~\(mins / 60)h \(mins % 60)m"
        }
        return (frac, text)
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
                    Text(follow.status == .tracking ? "Out of your sky · " + follow.statusText : follow.statusText)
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
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.accentColor.opacity(expanded ? 0.14 : (hovering ? 0.12 : 0.08)))
        .contentShape(Rectangle())
        .onHover { inside in
            hovering = inside
            if follow.aircraft != nil { if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
        }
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
                            Divider()
                        }
                        // Starlink trains only show up here while they are above the horizon.
                        ForEach(model.trains) { t in
                            if let st = model.state(t, lat: lat, lon: lon, at: ctx.date), st.aboveHorizon {
                                SatRow(target: t, state: st)
                                Divider()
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

    var body: some View {
        HStack {
            TargetIcon(symbol: target.symbol).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(target.name).bold()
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
        }.padding(.horizontal, 10).padding(.vertical, 6)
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
                    .foregroundStyle(on ? Color.accentColor : .secondary)
            }
            .buttonStyle(.borderless)
            .disabled(past)
            .help(on ? "Reminder set for 5 minutes before. Click to cancel." : "Remind me 5 minutes before")
            .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
        }.padding(.horizontal, 10).padding(.vertical, 6)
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
                .foregroundStyle(following ? Color.accentColor : (hovering ? Color.primary : Color.secondary.opacity(0.6)))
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
