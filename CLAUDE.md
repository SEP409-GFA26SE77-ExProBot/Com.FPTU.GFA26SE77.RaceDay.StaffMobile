@AGENTS.md

# RaceDay StaffMobile — Claude Code notes

Flutter app for event staff (Race-staff, Photographer): kit check-in (QR, BIB, CCCD), GPS sharing after the organizer's QR check-in, incident reports. Backend is the RaceDay WebAPI (see its `CLAUDE.md`).

## Recent changes (2026-11-28 / 29)

- Check-in precedes kit handover. Outside the event window, the server returns `KIT_OUTSIDE_WINDOW` for every role; there is no reason field or override action. Offline replay sends the original `capturedAtUtc` once, without adding a reason: in-window scans within 24 hours can sync after closing; rejected scans remain failed, not checked in. Kit confirmation requires an already synchronized check-in, a photo, network and server time inside the window.
- `AppException` carries the API `code`; `api_client.dart` parses it.
- Broom wagon (Race-staff with duty "Xe chốt đoàn"): `PositioningApi.report` returns `(zone, broomCheckpoint)`; when the server records a new checkpoint arrival, `PositionTracking.broomArrival` is set for 15 s and `workspace_scaffold.dart` shows the green "Đã tới checkpoint …" toast. DNF of runners behind the broom is done by the server.

## Group tickets (2026-12-13)

- Check-in list, preview and result include `groupId` and `isProxy`. Show individual/group/proxy-registration badges. The "Xem thành viên" sheet loads all statuses via `GET /api/v1/event/check-ins?eventId=...&groupId=...`; the API uses the existing event check-in authorization and returns no identity-document or ticket credentials in this list.
- The group member sheet has no member lookup/check-in shortcut. Scanning a QR and a BIB/CCCD lookup both only open the runner panel (`CheckInController.submit`); nothing is recorded until «Xác nhận check-in» (`verify`). The panel shows date of birth, gender, an identity status line (`IdentityCheck`, same wording as UserWeb/admin-fe) and opens the runner's identity photo from `GET /api/v1/event/registrations/{id}/identity-photo`; the photo is never written to the device and is dropped from the image cache on close. Kit confirmation remains per registration. Group cache and on-screen counts update only for the affected registration.
- The "Người khác nhận hộ" checkbox and pickup-person inputs are removed from StaffMobile. Registration-on-behalf (`isProxy`) remains a ticket label; historical pickup audit fields and backend compatibility remain intact.
- Verified with Flutter tests (37), backend `CheckInWorkflowTests` (53), and Mobile MCP on a headless Pixel 6 using local fixture accounts. The fixture group has three members: one checked in with kit confirmed, one untouched, and one pending approval. No live payment or outbound email/push was used.

## Open work

- None of the changes above were run through `flutter analyze` / `flutter test` (no Flutter in the Claude environment). Run both before the next release; tests are in `test/check_in_flow_test.dart`.
- When the outside-zone banner and the broom toast show together, both add the top safe-area padding (small gap).
- Lost-QR recovery / BIB replacement request at the kit desk is not built (backend missing too).
- Full project gap list: WebAPI `CLAUDE.md`, section "Open work & gaps".
