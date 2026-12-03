import Foundation
@main struct CoreTests {
    static func main() throws {
        var event = Deadline()
        event.date = Date(timeIntervalSince1970: 100000)
        event.buffer = 30
        assert(Timing.leaveBy(event: event, duration: 3600).timeIntervalSince1970 == 94600)
        event.buffer = 0
        assert(Timing.leaveBy(event: event, duration: 3600).timeIntervalSince1970 == 96400)
        let decoded = try JSONDecoder().decode(Deadline.self, from: JSONEncoder().encode(event))
        assert(decoded == event)
        let now = Date()
        assert(Timing.countdown(to: now.addingTimeInterval(-1), now: now) == "Now")
        assert(Timing.countdown(to: now.addingTimeInterval(61), now: now) == "2m")
        let eta = Estimate(duration: 600, checked: now, leaveBy: now)
        assert(eta.isFresh(at: now.addingTimeInterval(899)))
        assert(!eta.isFresh(at: now.addingTimeInterval(900)))
        print("Deadline timing, persistence round-trip, countdown, and freshness checks passed.")
    }
}
