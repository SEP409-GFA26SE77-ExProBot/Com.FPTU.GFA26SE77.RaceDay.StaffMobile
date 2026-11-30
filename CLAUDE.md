@AGENTS.md

# RaceDay StaffMobile — Claude Code notes

Flutter app for event staff (Race-staff, Photographer): kit check-in (QR, BIB, CCCD), GPS sharing after the organizer's QR check-in, incident reports. Backend is the RaceDay WebAPI (see its `CLAUDE.md`).

## Recent changes (2026-11-28 / 29)

- Kit check-in: lookup by CCCD, "người khác nhận hộ" (proxy name + CCCD), outside the kit window the server answers `code = KIT_OUTSIDE_WINDOW` and the staff must enter a reason (`check_in_input.dart`, `check_in_controller.dart`, `check_in_screen.dart`). Offline queue sends `capturedAtUtc` and retries with the reason "Phát kit lúc mất mạng, đồng bộ sau"; proxy pickup is blocked offline.
- `AppException` carries the API `code`; `api_client.dart` parses it.
- Broom wagon (Race-staff with duty "Xe chốt đoàn"): `PositioningApi.report` returns `(zone, broomCheckpoint)`; when the server records a new checkpoint arrival, `PositionTracking.broomArrival` is set for 15 s and `workspace_scaffold.dart` shows the green "Đã tới checkpoint …" toast. DNF of runners behind the broom is done by the server.

## Open work

- None of the changes above were run through `flutter analyze` / `flutter test` (no Flutter in the Claude environment). Run both before the next release; tests are in `test/check_in_flow_test.dart`.
- When the outside-zone banner and the broom toast show together, both add the top safe-area padding (small gap).
- Lost-QR recovery / BIB replacement request at the kit desk is not built (backend missing too).
- Full project gap list: WebAPI `CLAUDE.md`, section "Open work & gaps".
