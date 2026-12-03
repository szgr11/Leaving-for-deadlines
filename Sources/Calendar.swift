import SwiftUI
import EventKit

extension Planner {
    func connectCalendar() async {
        do {
            guard try await eventStore.requestFullAccessToEvents() else { notice = "Calendar access was declined. Manual deadlines still work."; return }
            syncCalendar()
        } catch { notice = "Calendar access failed: \(error.localizedDescription)" }
    }
    func sourceKey(_ event: EKEvent) -> String {
        let occurrence = event.occurrenceDate.map { String($0.timeIntervalSince1970) } ?? "single"
        return "\(event.calendarItemIdentifier)|\(occurrence)"
    }
    func importDraft(_ source: EKEvent) -> Deadline {
        if let existing = events.first(where: { $0.calendarKey == sourceKey(source) }) { return existing }
        var event = Deadline()
        event.title = source.title ?? "Calendar event"
        event.date = source.startDate
        event.buffer = defaultBuffer
        event.commute = !(source.location ?? "").isEmpty && !source.isAllDay
        event.calendarKey = sourceKey(source)
        event.calendarLocation = source.location
        return event
    }
    func syncCalendar() {
        lastCalendarSync = Date()
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        calendars = eventStore.calendars(for: .event)
        let start = Date().addingTimeInterval(-7 * 86400)
        let end = Date().addingTimeInterval(30 * 86400)
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: calendars)
        calendarEvents = eventStore.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        var changed = false
        for i in events.indices {
            guard let key = events[i].calendarKey, events[i].date >= start, events[i].date < end else { continue }
            if let source = calendarEvents.first(where: { sourceKey($0) == key }), source.status != .canceled {
                var updated = events[i]
                updated.title = source.title ?? "Calendar event"
                updated.date = source.startDate
                updated.calendarMissing = false
                if updated.calendarLocation != source.location {
                    updated.calendarLocation = source.location
                    updated.destination = nil
                    notice = "A calendar location changed. Confirm the new destination in Edit before using its leave clock."
                }
                if updated != events[i] {
                    estimates[updated.id] = nil
                    errors[updated.id] = nil
                    events[i] = updated
                    changed = true
                }
            } else if events[i].calendarMissing != true {
                events[i].calendarMissing = true
                estimates[events[i].id] = nil
                changed = true
            }
        }
        if changed { generation += 1; persist() }
    }
}

struct CalendarBrowser: View {
    @ObservedObject var planner: Planner
    @Environment(\.dismiss) private var dismiss
    @State private var selectedCalendar = "all"
    @State private var editing: Deadline?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Calendar sync").font(.title2.bold()); Spacer(); Button("Close") { dismiss() } }
            Text("Calendars connected to this Mac. Selected events stay synced; nothing is written back.").foregroundStyle(.secondary)
            Picker("Calendar", selection: $selectedCalendar) {
                Text("All calendars").tag("all")
                ForEach(planner.calendars, id: \.calendarIdentifier) { Text($0.title).tag($0.calendarIdentifier) }
            }
            Text("Next 30 days · All-day events need a specific time before travel planning.").font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(planner.calendarEvents.enumerated()), id: \.offset) { _, event in
                        if event.startDate > Date() && (selectedCalendar == "all" || event.calendar.calendarIdentifier == selectedCalendar) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(event.title ?? "Calendar event").font(.headline)
                                    Text(event.isAllDay ? "All day" : event.startDate.formatted(date: .abbreviated, time: .shortened))
                                    Text(event.location ?? "No location").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(planner.events.contains(where: { $0.calendarKey == planner.sourceKey(event) }) ? "Configure" : "Add") { editing = planner.importDraft(event) }.disabled(event.isAllDay || event.status == .canceled)
                            }
                            Divider()
                        }
                    }
                    if planner.calendarEvents.isEmpty { Text("No events available. Add an account in macOS Calendar and grant access, then refresh.") }
                }
            }
            ForEach(planner.events.filter { $0.calendarMissing == true && !$0.completed }) { event in
                HStack { Text("Missing/canceled: \(event.title)").foregroundStyle(.orange); Spacer(); Button("Remove local copy") { planner.remove(event) } }
            }
            HStack { Button("Refresh calendar") { planner.syncCalendar() }; Spacer(); Text("macOS asks for full Calendar access; this app only reads.").font(.caption).foregroundStyle(.secondary) }
        }.padding(24).frame(width: 680, height: 520).sheet(item: $editing) { Editor(planner: planner, draft: $0) }
    }
}
