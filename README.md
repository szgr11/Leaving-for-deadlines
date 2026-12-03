# Leaving for Deadlines

A native Mac menu-bar planner that answers: **When should I leave?**

No Google API key. No mapping subscription. Traffic estimates come from Apple's native MapKit, not Google. Requires macOS 14 or later and internet access for maps.

## What it does

- Manual deadlines and in-person events in one local planner.
- Read-only calendar sync through macOS EventKit, including Google, iCloud, and Exchange calendars already added to the Mac.
- Choose which events to track; each has its own origin, confirmed destination, and early-arrival buffer.
- Arrive **30 minutes early** by default. Change the default or override each event, including setting zero.
- Traffic-aware Apple Maps driving estimates; future event estimates use the desired arrival time.
- A leave-by clock on every configured trip and a menu-bar countdown for the next event.
- Optional leave-time and deadline notifications, plus launch at login.
- Buttons to open Apple Maps or Google Maps for navigation.

**Leave by = event start − early-arrival buffer − estimated driving time.**

The buffer should cover parking, walking, security, and preparation. A 10:00 hearing, 30-minute early arrival, and 45-minute drive means leaving by 8:45.

## Build and run

This initial release is source-first. On your Mac:

1. Install Apple's Xcode Command Line Tools if needed: `xcode-select --install`.
2. Download this repository as a ZIP and extract it.
3. Open Terminal, type `bash `, drag `build.command` into Terminal, and press Return.
4. Move `build/Leaving for Deadlines.app` into Applications and open it.

The build runs timing tests, compiles a native app, and ad-hoc signs it locally. No paid developer account is needed to build locally. A downloaded CI build is not Developer ID signed or notarized; building locally is the recommended route for now.

GitHub Actions also tests and builds on macOS. After a successful run, its **Leaving-for-Deadlines-Mac** artifact contains the app ZIP. Runner architecture determines whether that artifact is Intel or Apple silicon; a local build matches your Mac.

## Calendar setup

1. Add your account to Apple's Calendar app / macOS Internet Accounts and allow its calendar to sync.
2. In Leaving for Deadlines, click **Calendar** and grant Calendar access.
3. Select a calendar, choose an event, and click **Add**.
4. Enable travel if needed, then search and select the exact origin and destination. Confirming a specific result avoids guessing among courthouses with similar names.
5. Set your arrival buffer and save.

Calendar titles and start times are authoritative. Edit them in your calendar app; this planner refreshes imported entries every five minutes and on EventKit change notifications while running. Only the chosen events are imported. The calendar browser covers the next 30 days. Existing imports are reconciled from seven days ago through 30 days ahead. Recurring instances are matched by their original occurrence date; provider identifier changes can require reimporting.

Missing or canceled events inside the sync window have alerts paused and appear for review in Calendar sync. A changed event location clears the confirmed destination and asks you to choose it again. All-day events are excluded from import because a leave time needs an actual appointment time. Create a timed calendar event for those.

This is personal scheduling software, **not a court-rule calculator**. It does not determine filing deadlines, count service days, adjust for court holidays, or replace the official docket/calendar.

## Traffic and alerts

Apple's `MKDirections.calculateETA()` provides expected traffic-aware driving times. Automatic checks run roughly every five minutes while an upcoming trip is within 24 hours; up to 12 trips in that window are checked serially. Use **Check traffic** on any trip for an individual estimate. Apple can throttle requests; service errors and stale estimates are displayed rather than replaced with fictional traffic.

Estimates older than 15 minutes are marked stale and do not trigger travel alerts. Mapping estimates are held only in memory and refreshed after relaunch. The app must be running and the Mac awake for checks and notifications. Alerts are evaluated approximately every 30 seconds; they are not guaranteed delivery and cannot wake a sleeping Mac. This version does not send phone notifications.

The menu-bar travel countdown uses the next event by start time; individual cards show each trip's leave-by time. Trips assume their configured origin, not automatic location tracking or a calculated multi-stop itinerary.

## Privacy and cost

No account, backend, API key, or subscription is required by this app. Native MapKit supplies the mapping service; this does not mean unlimited requests or guaranteed availability. Search queries and route coordinates go to Apple for maps. Clicking Google Maps shares that route with Google. Calendar sync is read-only in code, although macOS calls its required permission **full Calendar access**.

Only selected event titles, dates, locations, and preferences are stored locally at `~/Library/Application Support/LeavingForDeadlines/deadlines.json`. No private calendar data belongs in this repository. You can use manual deadlines without granting Calendar access, and notifications are opt-in.

## Validation

Core checks cover buffer arithmetic, zero buffer, persistence, countdown rounding, and stale-estimate detection. GitHub's macOS workflow compiles the complete app. Live Maps, calendar permission, provider sync behavior, notifications, and login launch still require interactive testing on a Mac.

## References

- [Apple MapKit directions](https://developer.apple.com/documentation/mapkit/mkdirections)
- [Traffic-aware expected travel time](https://developer.apple.com/documentation/mapkit/mkdirections/etaresponse/expectedtraveltime)
- [Calendar access](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui)
