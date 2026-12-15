import 'package:shared_preferences/shared_preferences.dart';

class StaffEventSelectionStore {
  final SharedPreferences preferences;
  final String userId;
  StaffEventSelectionStore(this.preferences, this.userId);
  String get _key =>
      'raceday_staff_selected_event_${Uri.encodeComponent(userId)}';
  String? get eventId => preferences.getString(_key);
  Future<void> save(String eventId) async {
    await preferences.setString(_key, eventId);
  }

  Future<void> clear() async {
    await preferences.remove(_key);
  }
}
