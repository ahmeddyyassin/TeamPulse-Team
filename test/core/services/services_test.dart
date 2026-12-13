import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/location_service.dart';
import 'package:teampulse_1/core/services/notification_service.dart';
import 'package:teampulse_1/core/services/preferences_service.dart';
import 'package:teampulse_1/core/services/storage_service.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';

/// A client that never reaches a real server: the address is a dummy and
/// automatic token refresh is off.
SupabaseClient _offlineClient() {
  return SupabaseClient(
    'http://localhost:1',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
}

/// A made-up session for a fake user, so the login state can be tested
/// without logging in. The token is unsigned test data, not a real token.
String _fakeSessionJson(String userId) {
  String part(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final expiresAt = DateTime.now().add(const Duration(hours: 1));
  final token = [
    part({'alg': 'none', 'typ': 'JWT'}),
    part({'sub': userId, 'exp': expiresAt.millisecondsSinceEpoch ~/ 1000}),
    'test',
  ].join('.');
  return jsonEncode({
    'access_token': token,
    'token_type': 'bearer',
    'expires_in': 3600,
    'expires_at': expiresAt.millisecondsSinceEpoch ~/ 1000,
    'refresh_token': 'test-refresh',
    'user': {
      'id': userId,
      'aud': 'authenticated',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'created_at': '2026-12-01T10:00:00Z',
    },
  });
}

void main() {
  group('SupabaseService', () {
    test('starts logged out', () {
      final service = SupabaseService(_offlineClient());
      expect(service.isLoggedIn, isFalse);
      expect(service.currentUserId, isNull);
      service.dispose();
    });

    test('tells listeners when the user logs in', () async {
      final client = _offlineClient();
      final service = SupabaseService(client);
      var notifications = 0;
      service.addListener(() => notifications++);

      // Restores the fake session locally; nothing is sent to a server.
      await client.auth.recoverSession(_fakeSessionJson('user-1'));
      await Future<void>.delayed(Duration.zero); // let the event arrive
      expect(service.isLoggedIn, isTrue);
      expect(service.currentUserId, 'user-1');
      expect(notifications, greaterThan(0));

      service.dispose();
    });
  });

  group('PreferencesService', () {
    test('theme mode defaults to system, then is remembered', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await PreferencesService.load();
      expect(prefs.themeMode, ThemeMode.system);

      await prefs.setThemeMode(ThemeMode.dark);
      final reopened = await PreferencesService.load();
      expect(reopened.themeMode, ThemeMode.dark);
    });

    test('an unknown saved value falls back to system', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'purple'});
      final prefs = await PreferencesService.load();
      expect(prefs.themeMode, ThemeMode.system);
    });

    test('works without phone storage (nothing is remembered)', () async {
      final prefs = PreferencesService(null);
      await prefs.setThemeMode(ThemeMode.light);
      expect(prefs.themeMode, ThemeMode.system);
    });
  });

  group('StorageService', () {
    test('builds the path the storage rules expect', () {
      final path = StorageService.proofImagePath(
        projectId: 'p1',
        taskId: 't1',
        userId: 'u1',
        time: DateTime.fromMillisecondsSinceEpoch(1764583200000),
      );
      expect(path, 'p1/t1/u1/1764583200000.jpg');
    });
  });

  group('LocationService', () {
    test('returns null instead of throwing when location is unavailable',
        () async {
      // There's no GPS in a unit test, so this checks the "never throws" rule.
      expect(await LocationService().currentPosition(), isNull);
    });
  });

  group('Safe stubs', () {
    test('NotificationService methods complete without errors', () async {
      final task = Task.fromJson({
        'id': 't1',
        'project_id': 'p1',
        'title': 'Report',
        'description': null,
        'assignee_id': 'u1',
        'status': 'todo',
        'priority': 'medium',
        'due_date': '2026-12-03T14:00:00+00:00',
        'created_by': 'u2',
        'created_at': '2026-12-01T10:00:00+00:00',
        'updated_at': '2026-12-01T10:00:00+00:00',
      });
      final notifications = NotificationService();
      await notifications.init();
      await notifications.scheduleDeadlineReminders(task);
      await notifications.cancelReminders('t1');
      await notifications.rescheduleAll([task]);
    });

    test('reminders are fixed at 24 h and 1 h before the deadline', () {
      expect(NotificationService.reminderOffsets,
          [const Duration(hours: 24), const Duration(hours: 1)]);
    });
  });
}
