import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../library/data/datasources/library_api.dart';
import '../../domain/repositories/translation_repository.dart';

class SavedTranslations implements TranslationRepository {
  SavedTranslations(this._prefs, this._api);

  final SharedPreferences _prefs;
  final LibraryApi? _api;
  static const _path = 'me/saved-translations';
  static const _local = 'guest_saved_translations_v1';
  Future<List<SavedPhrase>>? _cache;

  @override
  bool get guest => _api == null;

  SavedPhrase _decode(Json json) {
    final source = json['bookSnapshot'] ?? json['sourceMetadata'];
    return (
      id: json['id'] as String,
      revision: json['revision'] as int,
      phrase: (
        text: json['selectedText'] as String,
        translation: json['translation'] as String,
        explanation: json['explanation'] as String? ?? '',
        context: json['context'] as String? ?? '',
        title: source?['title'] as String? ?? '',
        author: source?['author'] as String? ?? '',
        bookId: json['bookId'] as String?,
      ),
    );
  }

  Json _encode(String id, Phrase p) => {
    'id': id,
    'bookId': ?p.bookId,
    'selectedText': p.text,
    'translation': p.translation,
    'explanation': p.explanation,
    'context': p.context,
    'targetLanguage': 'ru',
    if (p.bookId == null)
      'sourceMetadata': {'title': p.title, 'author': p.author, 'edition': ''},
  };

  Future<List<SavedPhrase>> _load() async {
    final api = _api;
    final rows = api == null
        ? (_prefs.getStringList(_local) ?? []).map((s) => jsonDecode(s) as Json)
        : await api.pages(_path);
    return rows.where((r) => r['deletedAt'] == null).map(_decode).toList();
  }

  @override
  Future<List<SavedPhrase>> list({bool refresh = false}) async {
    if (refresh) _cache = null;
    final pending = _cache ??= _load();
    try {
      return await pending;
    } catch (_) {
      if (_cache == pending) _cache = null;
      rethrow;
    }
  }

  Future<void> _store(List<SavedPhrase> items) async {
    final rows = items.map((item) => jsonEncode({
      ..._encode(item.id, item.phrase), 'revision': item.revision,
    })).toList();
    if (!await _prefs.setStringList(_local, rows)) {
      throw StateError('Не удалось записать словарь');
    }
    _cache = Future.value(items);
  }

  @override
  Future<SavedPhrase> save(Phrase phrase, {SavedPhrase? fromGuest}) async {
    final api = _api;
    final id = fromGuest?.id ?? const Uuid().v4();
    final items = await list();
    bool sameEntry(SavedPhrase item) => item.id == id ||
        (matches(item.phrase, phrase) && (fromGuest == null ||
            (item.phrase.context == phrase.context &&
             item.phrase.explanation == phrase.explanation)));
    final existing = items.where(sameEntry).firstOrNull;
    if (existing != null) return existing;
    if (api == null) {
      final item = (id: id, revision: 1, phrase: phrase);
      await _store([item, ...items]);
      return item;
    }
    final suffix = fromGuest == null ? '' : '/import';
    _cache = null;
    await api.request('POST', '/api/v1/$_path$suffix', owner: api.owner,
        operationId: const Uuid().v4(), data: _encode(id, phrase));
    return (await list(refresh: true)).firstWhere(sameEntry);
  }

  @override
  Future<void> remove(SavedPhrase item) async {
    final api = _api;
    if (api == null) {
      await _store((await list()).where((e) => e.id != item.id).toList());
      return;
    }
    _cache = null;
    await api.request('DELETE', '/api/v1/$_path/${item.id}', owner: api.owner,
        operationId: const Uuid().v4(), revision: item.revision);
  }
}
