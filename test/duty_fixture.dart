import 'package:http/http.dart' as http;
import 'package:staff_mobile/features/positioning/data/positioning_api.dart';
import 'package:staff_mobile/features/positioning/presentation/position_tracking.dart';

class DutyApiFixture extends PositioningApi {
  bool active;
  bool unavailable = false;
  DutyApiFixture({this.active = true}) : super('test');
  @override
  Stream<String> alerts(String eventId, http.Client client) =>
      const Stream.empty();

  @override
  Future<bool> isCheckedIn(String eventId) async {
    if (unavailable) throw Exception('offline');
    return active;
  }

  @override
  Future<void> checkIn(String eventId, String code) async {
    active = true;
  }

  @override
  Future<void> checkOut(String eventId) async {
    if (unavailable) throw Exception('offline');
    active = false;
  }
}

PositionTracking dutyTrackingFixture({DutyApiFixture? api}) =>
    PositionTracking('test', api: api ?? DutyApiFixture());
