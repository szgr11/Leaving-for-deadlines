# Developer notes — December 2, 2026

## Product direction
Build a proactive, local-first punctuality assistant, not a general-purpose AI agent. Core scheduling must remain deterministic, useful without prompts, and free of mandatory paid API keys. AI may later help classify events or integrate with agents, but must not be required for core functionality.

## Proposed roadmap (not implemented by this note)
- Dynamic departure alarms: refresh traffic estimates and adjust alerts; handle stale estimates, outages and notification deduplication.
- Event-specific preparation and arrival buffers: configurable presets for court hearings (parking, security, documents), flights, classes and meetings; default early arrival 30 minutes, with per-event overrides.
- Sequential appointments: calculate travel from the previous appointment or current location when available and authorized, rather than always from home. Account for event end times and uncertainty.
- Geographic conflict detection: flag non-overlapping events that cannot realistically be attended given travel and buffers; explain the conflict without automatically changing appointments.
- iPhone companion: synchronize settings and departure alerts; investigate iOS background execution and notification limitations before promising continuous traffic refresh.
- Distinguish in-person events, online meetings and filing deadlines; ask for missing addresses instead of inventing them.

## Priority real-world workflow
An attorney has three hearings at different courthouses. Calculate each leg, parking/security and preparation time, identify infeasible transitions, and recalculate remaining departure windows when an earlier hearing runs late. Allow manual overrides and show the estimate timestamp.

## Validation before AI expansion
Test multi-stop days, changing traffic, missing addresses, overlapping and geographically infeasible events, calendar edits, offline operation, sleeping Macs, and notification delivery. Compare predicted and actual arrival times with user consent. Preserve local privacy and avoid required subscriptions or personal API keys. Prioritize dependable mobile alerts and conflict detection before optional AI features.

## Future Functions Development — release checklist
Keep this backlog across releases. Review it before every build and upload; implement and test selected items, record deferred items explicitly, and update release notes. Do not mark an item complete merely because it is documented.

- [ ] Dynamic traffic-aware alarms and reliable fallback behavior.
- [ ] Event-type presets, preparation alarms, parking/security and customizable arrival buffers.
- [ ] Multi-stop itinerary planning and recalculation when appointments run late.
- [ ] Geographic conflict detection with actionable warnings.
- [ ] iPhone companion and reliable mobile notifications, subject to platform constraints.
- [ ] Calendar event classification, missing-address handling and manual overrides.
- [ ] Real-world commute and notification reliability testing.
- [ ] Optional AI/agent interoperability after core reliability is established.

Next release priority: sequential appointments, geographic conflicts, and configurable preparation buffers; assess mobile notification feasibility in parallel. Preserve unfinished items for subsequent releases.
