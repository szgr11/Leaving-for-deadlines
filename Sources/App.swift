import SwiftUI
import AppKit
import MapKit
import UserNotifications
import ServiceManagement
import EventKit

extension Place {
    var mapItem: MKMapItem {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)))
        item.name = name
        return item
    }
    init(item: MKMapItem) {
        name = [item.name, item.placemark.title].compactMap { $0 }.joined(separator: " · ")
        latitude = item.placemark.coordinate.latitude
        longitude = item.placemark.coordinate.longitude
    }
}

@MainActor final class Planner: ObservableObject {
    @Published var events: [Deadline] = []
    @Published var estimates: [UUID: Estimate] = [:]
    @Published var errors: [UUID: String] = [:]
    @Published var busy = false
    @Published var now = Date()
    @Published var notice = ""
    @Published var notifications = false
    @Published var defaultBuffer = UserDefaults.standard.object(forKey: "defaultBuffer") as? Int ?? 30
    let eventStore = EKEventStore()
    @Published var calendarEvents: [EKEvent] = []
    @Published var calendars: [EKCalendar] = []
    var lastCalendarSync = Date.distantPast
    private var calendarObserver: NSObjectProtocol?
    private var timer: Timer?
    private var lastAttempt = Date.distantPast
    private var notified = Set<UUID>()
    var generation = 0
    private let file: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LeavingForDeadlines")
        file = dir.appendingPathComponent("deadlines.json")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                events = try JSONDecoder().decode([Deadline].self, from: Data(contentsOf: file))
            }
        } catch { notice = "Could not load saved deadlines: \(error.localizedDescription). Existing file was left untouched." }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        calendarObserver = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: eventStore, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.syncCalendar() }
        }
        Task {
            notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
            syncCalendar()
            await refresh()
        }
    }
    var active: [Deadline] { events.filter { !$0.completed && $0.calendarMissing != true }.sorted { $0.date < $1.date } }
    var nextTrip: Deadline? { active.first { $0.commute && $0.date > now } }
    var status: String {
        if let trip = nextTrip, let eta = estimates[trip.id], eta.isFresh(at: now), errors[trip.id] == nil {
            return "Leave \(Timing.countdown(to: eta.leaveBy, now: now))"
        }
        if let event = active.first { return event.date < now ? "Overdue" : "Due \(Timing.countdown(to: event.date, now: now))" }
        return "Deadlines"
    }
    func save(_ event: Deadline) {
        if let i = events.firstIndex(where: { $0.id == event.id }) { events[i] = event }
        else { events.append(event) }
        estimates[event.id] = nil
        errors[event.id] = nil
        notified.remove(event.id)
        persist()
        generation += 1
        Task { await refresh() }
    }
    func remove(_ event: Deadline) {
        events.removeAll { $0.id == event.id }; estimates[event.id] = nil
        errors[event.id] = nil; generation += 1; persist()
    }
    func persist() {
        do { try JSONEncoder().encode(events).write(to: file, options: .atomic) }
        catch { notice = "Changes could not be saved: \(error.localizedDescription)" }
    }
    func tick() {
        now = Date()
        if now.timeIntervalSince(lastCalendarSync) >= 5 * 60 { syncCalendar() }
        if let trip = nextTrip, trip.targetArrival.timeIntervalSince(now) < 24 * 3600,
           now.timeIntervalSince(lastAttempt) >= 5 * 60 { Task { await refresh() } }
        for event in active where !notified.contains(event.id) {
            let trigger: Date
            let text: String
            if event.commute {
                guard let eta = estimates[event.id], eta.isFresh(at: now), errors[event.id] == nil else { continue }
                trigger = eta.leaveBy
                text = "Leave for \(event.title). Allow \(Timing.minutes(eta.duration)) min driving plus \(event.buffer) min early arrival."
            } else {
                trigger = event.targetArrival
                text = "\(event.title) is due at \(event.date.formatted(date: .omitted, time: .shortened))."
            }
            if notifications && trigger <= now && event.date > now {
                notified.insert(event.id)
                let content = UNMutableNotificationContent()
                content.title = event.commute ? "Time to leave" : "Deadline approaching"
                content.body = text
                content.sound = .default
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: event.id.uuidString, content: content, trigger: nil))
            }
        }
    }
    func enableNotifications() async {
        do { notifications = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        catch { notice = error.localizedDescription }
        if !notifications { notice = "Notifications are disabled. Enable them in macOS System Settings." }
    }
    func refresh(only selected: Deadline? = nil) async {
        guard !busy else { return }
        now = Date()
        let candidates = selected.map { [$0] } ?? Array(active.filter { $0.commute && $0.date > now && $0.targetArrival.timeIntervalSince(now) < 24 * 3600 }.prefix(12))
        busy = true; lastAttempt = Date()
        let revision = generation
        defer { busy = false }
        for event in candidates {
        guard let origin = event.origin, let destination = event.destination else { continue }
        let request = MKDirections.Request()
        request.source = origin.mapItem; request.destination = destination.mapItem
        request.transportType = .automobile
        if event.targetArrival > Date() { request.arrivalDate = event.targetArrival }
        else { request.departureDate = Date() }
        do {
            let response = try await MKDirections(request: request).calculateETA()
            guard generation == revision, events.contains(event) else { return }
            guard response.expectedTravelTime.isFinite, response.expectedTravelTime > 0 else { throw URLError(.cannotParseResponse) }
            estimates[event.id] = Estimate(duration: response.expectedTravelTime, checked: Date(), leaveBy: Timing.leaveBy(event: event, duration: response.expectedTravelTime))
            errors[event.id] = nil
        } catch {
            guard generation == revision else { return }
            errors[event.id] = "Apple Maps unavailable: \(error.localizedDescription)"
        }
    }
    }
    func openGoogle(_ event: Deadline) {
        guard let a = event.origin, let b = event.destination else { return }
        var url = URLComponents(string: "https://www.google.com/maps/dir/")!
        url.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "origin", value: "\(a.latitude),\(a.longitude)"), URLQueryItem(name: "destination", value: "\(b.latitude),\(b.longitude)"), URLQueryItem(name: "travelmode", value: "driving")]
        if let url = url.url { NSWorkspace.shared.open(url) }
    }
}

struct PlacePicker: View {
    var title: String
    @Binding var selection: Place?
    @State var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var error = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            if let place = selection {
                HStack { Text(place.name).font(.callout); Spacer(); Button("Change") { selection = nil } }
            } else {
                HStack {
                    TextField("Search an address or place", text: $query)
                    Button(searching ? "Searching…" : "Find") { Task { await search() } }.disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                }
                ForEach(results.indices, id: \.self) { i in
                    Button { selection = Place(item: results[i]); results = [] } label: {
                        Text([results[i].name, results[i].placemark.title].compactMap { $0 }.joined(separator: " · ")).multilineTextAlignment(.leading)
                    }.buttonStyle(.link)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption) }
            }
        }
    }
    @MainActor private func search() async {
        searching = true; error = ""; results = []
        defer { searching = false }
        let request = MKLocalSearch.Request(); request.naturalLanguageQuery = query
        do {
            results = Array(try await MKLocalSearch(request: request).start().mapItems.prefix(5))
            if results.isEmpty { error = "No matches. Include city and state." }
        } catch { self.error = error.localizedDescription }
    }
}

struct Editor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var planner: Planner
    @State var draft: Deadline
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Plan your deadline").font(.title2.bold())
            TextField("Title", text: $draft.title).disabled(draft.calendarKey != nil)
            DatePicker("Due / event starts", selection: $draft.date).disabled(draft.calendarKey != nil)
            if draft.calendarKey != nil { Text("Date and title stay synced from Calendar. Edit them in your calendar app.").font(.caption).foregroundStyle(.secondary) }
            Toggle("I need to travel there", isOn: $draft.commute)
            Stepper("\(draft.commute ? "Arrive early" : "Remind before"): \(draft.buffer) minutes", value: $draft.buffer, in: 0...240, step: 5)
            if draft.commute {
                PlacePicker(title: "Leaving from", selection: $draft.origin)
                PlacePicker(title: "Going to", selection: $draft.destination, query: draft.calendarLocation ?? "")
                Text("Choose a specific result for each place. Include parking and walking in your early-arrival buffer.").font(.caption).foregroundStyle(.secondary)
            }
            HStack { Button("Cancel") { dismiss() }; Spacer(); Button("Save deadline") { planner.save(draft); dismiss() }.buttonStyle(.borderedProminent).disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty || (draft.commute && (draft.origin == nil || draft.destination == nil))) }
        }.padding(24).frame(width: 560)
    }
}

struct Dashboard: View {
    @ObservedObject var planner: Planner
    @State private var editing: Deadline?
    @State private var showCalendar = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading) { Text("Leaving for deadlines").font(.largeTitle.bold()); Text("A little less rushing.").foregroundStyle(.secondary) }
                Spacer()
                Button("Calendar") { Task { await planner.connectCalendar(); showCalendar = true } }
                Button("Add deadline") { var event = Deadline(); event.buffer = planner.defaultBuffer; editing = event }.buttonStyle(.borderedProminent)
            }
            HStack {
                Stepper("Default buffer: \(planner.defaultBuffer) min", value: $planner.defaultBuffer, in: 0...240, step: 5).onChange(of: planner.defaultBuffer) { UserDefaults.standard.set($0, forKey: "defaultBuffer") }
                Spacer()
                Button(planner.notifications ? "Notifications on" : "Enable notifications") { Task { await planner.enableNotifications() } }
                Button("Launch at login") {
                    Task {
                        do {
                            if SMAppService.mainApp.status == .enabled { try await SMAppService.mainApp.unregister() }
                            else { try SMAppService.mainApp.register() }
                            planner.notice = SMAppService.mainApp.status == .enabled ? "Launch at login enabled." : "Launch at login disabled or awaiting approval."
                        } catch { planner.notice = error.localizedDescription }
                    }
                }
            }
            if !planner.notice.isEmpty { Text(planner.notice).font(.callout).foregroundStyle(.orange) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if planner.active.isEmpty { Text("Your day has room. Add a deadline to get started.").padding(30).foregroundStyle(.secondary) }
                    ForEach(planner.active) { event in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(event.title).font(.title3.bold()); Spacer()
                                Text(event.date < planner.now ? "Overdue" : Timing.countdown(to: event.date, now: planner.now)).foregroundStyle(event.date < planner.now ? .red : .secondary)
                            }
                            Text(event.date.formatted(date: .abbreviated, time: .shortened))
                            if event.commute {
                                Text("\(event.origin?.name ?? "Origin") → \(event.destination?.name ?? "Destination")").font(.callout).foregroundStyle(.secondary)
                                if let eta = planner.estimates[event.id] {
                                    Text("Leave by \(eta.leaveBy.formatted(date: .abbreviated, time: .shortened))").font(.title2.bold()).foregroundStyle(eta.isFresh(at: planner.now) && planner.errors[event.id] == nil ? Color.accentColor : .secondary)
                                    Text("\(Timing.minutes(eta.duration)) min driving + \(event.buffer) min early · Apple Maps").font(.callout)
                                    Text("Checked \(eta.checked.formatted(date: .omitted, time: .shortened))\(eta.isFresh(at: planner.now) ? "" : " · Stale — refresh before relying on this")").font(.caption).foregroundStyle(.secondary)
                                } else { Text(event.id == planner.nextTrip?.id ? "Refresh to get a traffic estimate." : "Traffic checks cover the next 24 hours. You can check this trip now.").foregroundStyle(.secondary) }
                                if let error = planner.errors[event.id] { Text(error).font(.caption).foregroundStyle(.orange) }
                            } else { Text("Reminder \(event.buffer) min before due time").foregroundStyle(.secondary) }
                            HStack {
                                Button("Edit") { editing = event }
                                if event.commute {
                                    Button("Check traffic") { Task { await planner.refresh(only: event) } }.disabled(planner.busy || event.origin == nil || event.destination == nil)
                                    Button("Apple Maps") { if let a = event.origin, let b = event.destination { MKMapItem.openMaps(with: [a.mapItem, b.mapItem], launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]) } }
                                    Button("Google Maps") { planner.openGoogle(event) }
                                }
                                Spacer()
                                Button("Done") { var done = event; done.completed = true; planner.save(done) }
                                Button("Delete", role: .destructive) { planner.remove(event) }
                            }.buttonStyle(.borderless)
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            HStack {
                Text("Apple Maps traffic estimates · No API key").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(planner.busy ? "Checking traffic…" : "Refresh traffic") { Task { await planner.refresh() } }.disabled(planner.busy)
            }
            if planner.events.contains(where: { $0.calendarMissing == true && !$0.completed }) { Text("Some imported events are missing or canceled in Calendar. Their alerts are paused; review them in Calendar sync.").font(.caption).foregroundStyle(.orange) }
            Text("Keep this app running and your Mac awake for live checks and alerts. Estimates can change; arrival is not guaranteed.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(minWidth: 800, minHeight: 580).sheet(item: $editing) { Editor(planner: planner, draft: $0) }.sheet(isPresented: $showCalendar) { CalendarBrowser(planner: planner) }
    }
}

@main @MainActor struct LeavingApp: App {
    @StateObject private var planner = Planner()
    var body: some Scene {
        WindowGroup("Leaving for deadlines", id: "planner") { Dashboard(planner: planner) }
        MenuBarExtra { MenuContent(planner: planner) } label: { Label(planner.status, systemImage: "car.side") }
    }
}
struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var planner: Planner
    var body: some View {
        Text(planner.status)
        Button("Open planner") { openWindow(id: "planner"); NSApp.activate(ignoringOtherApps: true) }
        Button("Refresh traffic") { Task { await planner.refresh() } }.disabled(planner.busy)
        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }
}
