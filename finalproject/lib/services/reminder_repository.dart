import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reminder.dart';

class ReminderRepository {
  ReminderRepository(this._preferences);

  static const _storageKey = 'easy_reminders.reminders';

  final SharedPreferences _preferences;

  static Future<ReminderRepository> create() async {
    return ReminderRepository(await SharedPreferences.getInstance());
  }

  List<Reminder> load() {
    final encoded = _preferences.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return [];
    final decoded = jsonDecode(encoded) as List<Object?>;
    return decoded
        .map((value) => Reminder.fromJson(value! as Map<String, Object?>))
        .toList();
  }

  Future<void> save(List<Reminder> reminders) async {
    final encoded = jsonEncode(
      reminders.map((reminder) => reminder.toJson()).toList(),
    );
    await _preferences.setString(_storageKey, encoded);
  }

  Future<void> clear() async {
    await _preferences.remove(_storageKey);
  }
}
