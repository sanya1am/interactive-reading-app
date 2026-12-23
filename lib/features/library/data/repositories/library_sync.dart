import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:epubx/epubx.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/book.dart';
import '../../domain/repositories/reading_repository.dart';
import '../datasources/library_api.dart';
import '../datasources/library_local_datasource.dart';
import '../models/book_model.dart';

Future<({String hash, List<String> paths})> _inspectEpub(String path) async {
  final bytes = await File(path).readAsBytes();
  final epub = await EpubReader.openBook(bytes);
  final package = epub.Schema!.Package!;
  final manifest = {
    for (final item in package.Manifest!.Items!) item.Id: item.Href,
  };
  return (
    hash: sha256.convert(bytes).toString(),
    paths: [for (final item in package.Spine!.Items!) manifest[item.IdRef] ?? ''],
  );
}

Json progressBody(String cfi, double progress, String hash, List<String> paths, DateTime recorded) {
  final step = RegExp(r'^epubcfi\(/6(?:\[[^\]]*\])?/(\d+)').firstMatch(cfi);
  if (step == null) throw const FormatException('CFI');
  final index = int.parse(step[1]!) ~/ 2 - 1;
  if (index < 0 || index >= paths.length || paths[index].isEmpty) {
    throw const FormatException('EPUB spine');
  }
  return {
    'locator': {
      'schemaVersion': 1,
      'type': 'EPUB',
      'contentHash': hash,
      'href': paths[index],
      'position': {'scheme': 'EPUB_CFI', 'value': cfi},
    },
    'percent': double.parse((progress.clamp(0, 1) * 100).toStringAsFixed(2)),
    'clientRecordedAt': recorded.toUtc().toIso8601String(),
  };
}

class LibrarySync implements ReadingRepository {
  LibrarySync(this._prefs, this._request, this._owner, this._local);

  final LibraryLocalDataSource _local;

  final SharedPreferences _prefs;
  final AccountRequest _request;
  final String? Function() _owner;
  final _timers = <String, Timer>{};
  final _spines = <String, List<String>>{};
  Future<void> _tail = Future.value();

  LibraryApi? get api {
    final owner = _owner();
    return owner == null ? null : LibraryApi(_request, owner);
  }

  String _key(LibraryApi api, Book book) => _bookKey(api, book.id);

  String _bookKey(LibraryApi api, String id) =>
      'reading_sync_${sha256.convert(utf8.encode(api.owner))}_$id';

  String? serverBookId(String id) {
    final current = api;
    return current == null ? null : _read(_bookKey(current, id))['id'] as String?;
  }

  @override
  bool linked(Book book) {
    final current = api;
    return current != null && _prefs.containsKey(_key(current, book));
  }

  Json _read(String key) => jsonDecode(_prefs.getString(key) ?? '{}') as Json;

  Future<void> _save(String key, Json value) async {
    if (!await _prefs.setString(key, jsonEncode(value))) {
      throw const FileSystemException('Не удалось сохранить состояние синхронизации');
    }
  }

  Future<T> _serial<T>(Future<T> Function() task) {
    final next = _tail.then((_) => task());
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  @override
  Future<Book> connect(Book book, {bool open = false, bool useServer = false}) {
    final current = api;
    if (current == null) return Future.value(book);
    final key = _key(current, book);
    _timers.remove(key)?.cancel();
    return _serial(() async {
      final state = _read(key);
      if (state.isEmpty) {
        final file = await compute(_inspectEpub, book.filePath);
        _spines[key] = file.paths;
        final books = await current.pages('library/books');
        final match = books.where((item) =>
            item['book']['contentSha256'] == file.hash).firstOrNull;
        final id = match?['book']['id'] ?? book.id;
        if (match == null) {
          await current.command('POST', 'books', body: {
            'id': id,
            'contentSha256': file.hash,
            'format': 'EPUB',
            'title': book.title,
            'author': book.author ?? '',
            'edition': '',
          });
        }
        state.addAll({'id': id, 'hash': file.hash, 'newBook': match == null});
      }
      final path = 'books/${state['id']}';
      if (!useServer) await _flush(current, key, state);
      var view = await current.get('library/$path');
      if (view['book']['contentSha256'] != state['hash']) {
        throw const FormatException('Файл книги изменился');
      }
      if (open || (view['reading'] == null && book.lastCfi != null)) {
        await current.command('POST', '$path/open', revision: view['book']['revision']);
        view = await current.get('library/$path');
      }
      final progress = view['progress'];
      final locator = progress?['locator'];
      final remoteCfi = locator?['position']?['value'] as String?;
      if (locator != null && locator['contentHash'] != state['hash']) {
        throw const FormatException('Другая версия книги');
      }
      final firstLink = !_prefs.containsKey(key);
      if (firstLink && !useServer && remoteCfi != null && book.lastCfi != null &&
          remoteCfi != book.lastCfi) {
        throw const SyncConflict();
      }
      // A relocation can arrive while the book request is in flight.
      final latest = _read(key);
      if (latest['pending']?['key'] != state['pending']?['key'] ||
          latest['favorite'] != state['favorite']) {
        return book;
      }
      if (useServer) {
        state.remove('pending');
        state.remove('favorite');
      }
      final reading = view['reading'];
      final restart = remoteCfi == null && reading != null &&
          ((reading['ordinal'] as int? ?? 1) > 1 ||
              (state['run'] != null && state['run'] != reading['id']));
      state['bookRevision'] = view['book']['revision'];
      state['run'] = view['reading']?['id'];
      state['status'] = view['reading']?['status'];
      state['revision'] = progress?['revision'];
      final uploadFavorite = state.remove('newBook') == true && book.isFavorite;
      if (uploadFavorite) {
        state['favorite'] = true;
      }
      if (!restart && remoteCfi == null && book.lastCfi != null && state['run'] != null &&
          view['reading']['status'] == 'READING' && !useServer) {
        state['pending'] = _pending(book);
      }
      await _save(key, state);
      await _flush(current, key, state);
      if (_owner() != current.owner) throw const SyncConflict();
      final updated = (restart ? book.fromBeginning() : book).copyWith(
        isFavorite: uploadFavorite || view['book']['isFavorite'] == true,
        lastCfi: remoteCfi,
        readingProgress: remoteCfi == null ? null :
            ((progress['percent'] as num) / 100).clamp(0.0, 1.0).toDouble(),
      );
      final localBooks = await _local.getBooks();
      final index = localBooks.indexWhere((item) => item.id == book.id);
      if (index >= 0 && _owner() == current.owner) {
        final local = localBooks[index];
        if (local.lastCfi != book.lastCfi || local.isFavorite != book.isFavorite) {
          return local;
        }
        localBooks[index] = BookModel.fromEntity(updated);
        await _local.saveBooks(localBooks);
      }
      return updated;
    });
  }

  Json _pending(Book book) => {
    'key': const Uuid().v4(),
    'cfi': book.lastCfi,
    'percent': book.readingProgress,
    'at': DateTime.now().toUtc().toIso8601String(),
    'path': book.filePath,
  };

  Future<void> changed(Book book, {bool favorite = false}) async {
    final current = api;
    if (current == null || !linked(book)) return;
    final key = _key(current, book);
    final state = _read(key);
    if (favorite) {
      state['favorite'] = book.isFavorite;
    } else {
      if (book.lastCfi == null || state['status'] != 'READING') return;
      state['pending'] = _pending(book);
    }
    await _save(key, state);
    _timers.remove(key)?.cancel();
    _timers[key] = Timer(const Duration(seconds: 2), () {
      _timers.remove(key);
      unawaited(_serial(() => _flush(current, key, _read(key))).catchError(
        (Object _) {
          // Keep the durable pending change for the next open or manual sync.
        },
      ));
    });
  }

  Future<void> _flush(LibraryApi api, String key, Json state) async {
    if (state['bookRevision'] == null && state['run'] != null &&
        (state['pending'] != null || state['favorite'] != null)) {
      final view = await api.get('library/books/${state['id']}');
      if (view['reading']?['id'] != state['run']) throw const SyncConflict();
      state['bookRevision'] = view['book']['revision'];
      state['revision'] = view['progress']?['revision'];
    }
    if (state['favorite'] case final bool favorite) {
      final path = 'books/${state['id']}';
      await api.command('PATCH', path, body: {'isFavorite': favorite},
          revision: state['bookRevision']);
      final updated = await api.get('library/$path');
      final latest = _read(key);
      if (latest['favorite'] == favorite) latest.remove('favorite');
      latest['bookRevision'] = updated['book']['revision'];
      await _save(key, latest);
      state.addAll(latest);
      if (!latest.containsKey('favorite')) state.remove('favorite');
    }
    final pending = state['pending'] as Json?;
    if (pending == null) return;
    final path = pending['path'] as String;
    final paths = _spines[key] ??= (await compute(_inspectEpub, path)).paths;
    final recorded = DateTime.parse(pending['at']);
    final route = 'reading-runs/${state['run']}/progress';
    try {
      await api.command('PUT', route,
          body: progressBody(pending['cfi'], (pending['percent'] as num).toDouble(),
              state['hash'], paths, recorded),
          revision: state['revision'], key: pending['key']);
    } on DioException catch (error) {
      if (error.response?.statusCode == 412) throw const SyncConflict();
      rethrow;
    }
    final saved = await api.get('library/$route');
    if (saved['locator']?['position']?['value'] != pending['cfi']) {
      throw const SyncConflict();
    }
    final latest = _read(key);
    if (latest['pending']?['key'] == pending['key']) latest.remove('pending');
    latest['revision'] = saved['revision'];
    await _save(key, latest);
    state['revision'] = saved['revision'];
    state.remove('pending');
  }

  @override
  Future<ReadingOverview> history(String status) async {
    final current = api;
    if (current == null) throw StateError('Требуется вход');
    final summary = await current.get('me/reading-summary');
    final books = await current.pages('library/books');
    final byId = {for (final item in books) item['book']['id']: item};
    final readings = await current.pages('me/reading-history', status: status);
    if (_owner() != current.owner) throw StateError('Аккаунт изменился');
    return (
      catalog: books.map((view) => (
        id: view['book']['id'] as String,
        title: view['book']['title'] as String,
        revision: view['book']['revision'] as int,
        status: view['reading']?['status'] as String?,
        runId: view['reading']?['id'] as String?,
        runRevision: view['reading']?['revision'] as int?,
      )).toList(),
      books: summary['libraryBooks'] as int,
      finished: summary['finishedReadings'] as int,
      reading: summary['readingBooks'] as int,
      entries: readings.map((item) {
        final view = byId[item['bookId']];
        final active = view?['reading']?['id'] == item['id'];
        return (
          title: view?['book']['title'] as String? ?? 'Книга',
          status: item['status'] as String,
          started: DateTime.parse(item['startedAt']).toLocal(),
          ordinal: item['ordinal'] as int,
          id: item['id'] as String,
          revision: item['revision'] as int,
          current: active,
          percent: active ? (view?['progress']?['percent'] as num?)?.toDouble() : null,
        );
      }).toList(),
    );
  }

  @override
  Future<void> startAgain(AccountBook book) => _updateBook(book, delete: false);

  @override
  Future<void> deleteFromAccount(AccountBook book) => _updateBook(book, delete: true);

  Future<void> _updateBook(AccountBook book, {required bool delete}) {
    final current = api;
    if (current == null) throw StateError('Требуется вход');
    return _serial(() async {
      final path = 'books/${book.id}';
      final runId = const Uuid().v4();
      if (delete) {
        await current.command('DELETE', path, revision: book.revision);
      } else {
        var revision = book.revision;
        final wasActive = book.status == 'READING';
        if (wasActive) {
          if (book.runId == null || book.runRevision == null) {
            throw const SyncConflict();
          }
          await current.command('PATCH', 'reading-runs/${book.runId}',
              body: {'status': 'ABANDONED'}, revision: book.runRevision);
        }
        try {
          if (wasActive) {
            final view = await current.get('library/$path');
            final reading = view['reading'];
            if (reading != null && (reading['id'] != book.runId ||
                reading['status'] != 'ABANDONED')) {
              throw const SyncConflict();
            }
            revision = view['book']['revision'] as int;
          }
          await current.command('POST', '$path/reading-runs',
              body: {'runId': runId}, revision: revision);
        } catch (_) {
          if (wasActive) throw const RestartIncomplete();
          rethrow;
        }
      }

      final prefix = _bookKey(current, '');
      final keys = _prefs.getKeys().where((key) => key.startsWith(prefix));
      final reset = <String>{};
      for (final key in keys) {
        final state = _read(key);
        if (state['id'] != book.id) continue;
        _timers.remove(key)?.cancel();
        if (delete) {
          _spines.remove(key);
          await _prefs.remove(key);
        } else {
          reset.add(key.substring(prefix.length));
          state.remove('pending');
          state['run'] = runId;
          state['status'] = 'READING';
          // The next open loads the new run's actual revisions.
          state.remove('revision');
          state.remove('bookRevision');
          await _save(key, state);
        }
      }
      if (reset.isEmpty || current.owner != _owner()) return;
      final local = await _local.getBooks();
      await _local.saveBooks([
        for (final item in local)
          if (reset.contains(item.id))
            BookModel.fromEntity(item.fromBeginning())
          else
            item,
      ]);
    });
  }

  @override
  Future<void> changeStatus(ReadingEntry entry, String status) async {
    final current = api;
    if (current == null) throw StateError('Требуется вход');
    await current.command('PATCH', 'reading-runs/${entry.id}',
        revision: entry.revision, body: {'status': status});
  }
}
