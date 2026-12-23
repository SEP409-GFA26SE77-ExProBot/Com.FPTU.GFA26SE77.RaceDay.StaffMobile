@AGENTS.md

# RaceDay StaffMobile — Claude Code notes

Flutter app for event staff (Race-staff, Photographer): kit check-in (QR, BIB, CCCD), GPS sharing after the organizer's QR check-in, incident reports. Backend is the RaceDay WebAPI (see its `CLAUDE.md`).

## Recent changes (2026-11-28 / 29)

- Kit check-in: lookup by CCCD, "người khác nhận hộ" (proxy name + CCCD), outside the kit window the server answers `code = KIT_OUTSIDE_WINDOW` and the staff must enter a reason (`check_in_input.dart`, `check_in_controller.dart`, `check_in_screen.dart`). Offline queue sends `capturedAtUtc` and retries with the reason "Phát kit lúc mất mạng, đồng bộ sau"; proxy pickup is blocked offline.
- `AppException` carries the API `code`; `api_client.dart` parses it.
- Broom wagon (Race-staff with duty "Xe chốt đoàn"): `PositioningApi.report` returns `(zone, broomCheckpoint)`; when the server records a new checkpoint arrival, `PositionTracking.broomArrival` is set for 15 s and `workspace_scaffold.dart` shows the green "Đã tới checkpoint …" toast. DNF of runners behind the broom is done by the server.

## Group tickets (2026-12-13)

- Check-in list, preview and result include `groupId` and `isProxy`. Show individual/group/proxy-registration badges. The "Xem thành viên" sheet loads all statuses via `GET /api/v1/event/check-ins?eventId=...&groupId=...`; the API uses the existing event check-in authorization and returns no identity-document or ticket credentials in this list.
- The group member sheet has no member lookup/check-in shortcut. Staff scan the member's QR or enter BIB/CCCD on the main check-in screen to verify and check in. Kit confirmation remains per registration. Group cache and on-screen counts update only for the affected registration.
- The "Người khác nhận hộ" checkbox and pickup-person inputs are removed from StaffMobile. Registration-on-behalf (`isProxy`) remains a ticket label; historical pickup audit fields and backend compatibility remain intact.
- Verified with Flutter tests (37), backend `CheckInWorkflowTests` (53), and Mobile MCP on a headless Pixel 6 using local fixture accounts. The fixture group has three members: one checked in with kit confirmed, one untouched, and one pending approval. No live payment or outbound email/push was used.

## Open work

- None of the changes above were run through `flutter analyze` / `flutter test` (no Flutter in the Claude environment). Run both before the next release; tests are in `test/check_in_flow_test.dart`.
- When the outside-zone banner and the broom toast show together, both add the top safe-area padding (small gap).
- Lost-QR recovery / BIB replacement request at the kit desk is not built (backend missing too).
- Full project gap list: WebAPI `CLAUDE.md`, section "Open work & gaps".
