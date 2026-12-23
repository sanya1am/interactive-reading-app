import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/library/data/datasources/library_api.dart';

class Appearance extends ChangeNotifier {
  Appearance(this._prefs, this._request) {
    _restore();
  }

  final SharedPreferences _prefs;
  final AccountRequest _request;
  String? _owner;
  String? language;
  ThemeMode theme = ThemeMode.system;
  bool busy = false;
  bool failed = false;
  bool pending = false;
  int _generation = 0;
  bool _followDevice = false;

  String get _key => 'appearance_v1_${_owner ?? 'guest'}';
  static const supported = [Locale('ru'), Locale('en')];

  static Locale resolve(Locale? device, Iterable<Locale> locales) =>
      locales.where((item) => item.languageCode == device?.languageCode)
          .firstOrNull ?? const Locale('ru');

  void _restore() {
    final data = jsonDecode(_prefs.getString(_key) ?? '{}') as Map;
    _followDevice = data['followDevice'] == true;
    language = data['language'];
    theme = ThemeMode.values.byName(data['theme'] ?? 'system');
    pending = data['pending'] == true;
  }

  Future<void> bind(String? owner) async {
    if (_owner == owner) return;
    _generation++;
    _owner = owner;
    failed = false;
    busy = false;
    _restore();
    if (owner == null) {
      notifyListeners();
    } else {
      await sync();
    }
  }

  Future<void> _save() async {
    await _prefs.setString(_key, jsonEncode({
      'theme': theme.name,
      'language': language,
      'followDevice': _followDevice,
      'pending': pending,
    }));
  }

  Future<void> change(ThemeMode mode, String? code) async {
    if (busy) return;
    theme = mode;
    language = code;
    _followDevice = code == null;
    pending = _owner != null;
    final generation = _generation;
    notifyListeners();
    await _save();
    if (generation == _generation && pending) await sync();
  }

  Future<void> sync() async {
    final owner = _owner;
    if (owner == null || busy) return;
    final generation = _generation;
    busy = true;
    failed = false;
    notifyListeners();
    try {
      final profile = await _request('GET', '/api/v1/me', owner: owner) as Map;
      if (generation != _generation) return;
      final settings = profile['settings'] as Map;
      final revision = settings['revision'] as int;
      if (pending) {
        final device = WidgetsBinding.instance.platformDispatcher.locale;
        final code = language ?? resolve(device, supported).languageCode;
        await _request('PATCH', '/api/v1/me/settings', owner: owner, data: {
          'theme': theme.name.toUpperCase(),
          'uiLanguage': code,
          'revision': revision,
        });
        if (generation != _generation) return;
        pending = false;
      } else {
        theme = ThemeMode.values.byName((settings['theme'] as String).toLowerCase());
        // Use the device locale for a new profile or an explicit local override.
        if (revision > 0 && !_followDevice) {
          language = settings['uiLanguage'];
        }
      }
      await _save();
    } catch (_) {
      if (generation == _generation) failed = true;
    } finally {
      if (generation == _generation) {
        busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
