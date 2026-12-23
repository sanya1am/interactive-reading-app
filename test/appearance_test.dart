import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/app/appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings use the current revision and retry only for their owner', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var serverRevision = 2;
    var offline = false;
    final writes = <Map<String, dynamic>>[];
    final settings = Appearance(prefs, (method, path, {
      required owner, data, operationId, revision,
    }) async {
      expect(owner, 'reader@example.test');
      if (method == 'GET') {
        expect(path, '/api/v1/me');
        return {'settings': {'theme': 'LIGHT', 'uiLanguage': 'en', 'revision': serverRevision}};
      }
      expect(method, 'PATCH');
      expect(path, '/api/v1/me/settings');
      writes.add(data!);
      if (offline) throw StateError('offline');
      return {...data, 'revision': serverRevision + 1};
    });
    await settings.bind('reader@example.test');
    expect(settings.theme, ThemeMode.light);
    expect(settings.language, 'en');
    offline = true;
    await settings.change(ThemeMode.dark, 'ru');
    expect(settings.failed, isTrue);
    await settings.bind(null);
    expect(settings.theme, ThemeMode.system);
    expect(settings.language, isNull);
    serverRevision = 3;
    offline = false;
    await settings.bind('reader@example.test');
    expect(writes, [
      {'theme': 'DARK', 'uiLanguage': 'ru', 'revision': 2},
      {'theme': 'DARK', 'uiLanguage': 'ru', 'revision': 3},
    ]);
    expect(settings.pending, isFalse);
    expect(settings.theme, ThemeMode.dark);
    settings.dispose();
  });
}
