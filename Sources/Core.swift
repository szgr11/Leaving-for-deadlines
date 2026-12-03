import Foundation

struct Place: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
}
struct Deadline: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var date = Date().addingTimeInterval(3600)
    var buffer = 30
    var commute = true
    var origin: Place?
    var destination: Place?
    var completed = false
    var calendarKey: String?
    var calendarLocation: String?
    var calendarMissing: Bool?
    var targetArrival: Date { date.addingTimeInterval(-Double(buffer) * 60) }
}
struct Estimate {
    var duration: TimeInterval
    var checked: Date
    var leaveBy: Date
    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(checked) < 15 * 60 }
}
enum Timing {
    static func leaveBy(event: Deadline, duration: TimeInterval) -> Date {
        event.targetArrival.addingTimeInterval(-duration)
    }
    static func minutes(_ interval: TimeInterval) -> Int { Int(ceil(interval / 60)) }
    static func countdown(to date: Date, now: Date) -> String {
        let minutes = self.minutes(date.timeIntervalSince(now))
        if minutes <= 0 { return "Now" }
        if minutes >= 1440 { return "\(minutes / 1440)d \((minutes % 1440) / 60)h" }
        if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m" }
        return "\(minutes)m"
    }
}
