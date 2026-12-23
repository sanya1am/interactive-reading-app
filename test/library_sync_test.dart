import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/features/library/data/models/book_model.dart';
import 'package:interactive_reading_app/features/library/data/datasources/library_local_datasource.dart';
import 'package:interactive_reading_app/features/library/domain/entities/book.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:interactive_reading_app/features/library/data/datasources/library_api.dart';
import 'package:interactive_reading_app/features/library/data/repositories/library_sync.dart';

void main() {
  test('active reading is stopped before restarting with a fresh book revision', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final calls = <String>[];
    final sync = LibrarySync(prefs, (method, path, {
      required owner, data, operationId, revision,
    }) async {
      calls.add('$method $path');
      if (method == 'PATCH') {
        expect(revision, 7);
        expect(data, {'status': 'ABANDONED'});
      } else if (method == 'GET') {
        return {
          'book': {'revision': 5},
          'reading': {'id': 'old', 'status': 'ABANDONED'},
        };
      } else {
        expect(revision, 5);
        expect(data?['runId'], isNotEmpty);
      }
      return null;
    }, () => 'reader', LibraryLocalDataSourceImpl(prefs));
    await sync.startAgain((id: 'remote', title: 'Book', revision: 4,
        status: 'READING', runId: 'old', runRevision: 7));
    expect(calls, [
      'PATCH /api/v1/library/reading-runs/old',
      'GET /api/v1/library/books/remote',
      'POST /api/v1/library/books/remote/reading-runs',
    ]);
  });

  test('rereading resets the bookmark and account deletion keeps the local file', () async {
    final key = 'reading_sync_${sha256.convert(utf8.encode("reader"))}_local';
    SharedPreferences.setMockInitialValues({
      key: jsonEncode({'id': 'remote', 'status': 'FINISHED', 'run': 'old',
          'pending': {'key': 'previous'}}),
    });
    final prefs = await SharedPreferences.getInstance();
    final local = LibraryLocalDataSourceImpl(prefs);
    await local.saveBooks([
      BookModel(id: 'local', title: 'Book', filePath: 'book.epub',
          importedAt: DateTime.utc(2026), isFavorite: true,
          lastCfi: 'old', readingProgress: 1, lastPageIndex: 90),
    ]);
    final calls = <String>[];
    final sync = LibrarySync(prefs, (method, path, {
      required owner, data, operationId, revision,
    }) async {
      calls.add('$method $path');
      expect(operationId, isNotEmpty);
      expect(revision, 4);
      if (method == 'POST') expect(data?['runId'], isNotEmpty);
      return null;
    }, () => 'reader', local);
    const book = (id: 'remote', title: 'Book', revision: 4, status: 'FINISHED',
        runId: 'old', runRevision: 7);
    await sync.startAgain(book);
    final reset = (await local.getBooks()).single;
    expect(reset.readingProgress, 0);
    expect(reset.lastCfi, isNull);
    expect(reset.lastPageIndex, 0);
    expect(reset.isFavorite, isTrue);
    expect(jsonDecode(prefs.getString(key)!)['pending'], isNull);
    await sync.deleteFromAccount(book);
    expect(sync.linked(reset), isFalse);
    expect((await local.getBooks()).single.filePath, 'book.epub');
    expect(calls, [
      'POST /api/v1/library/books/remote/reading-runs',
      'DELETE /api/v1/library/books/remote',
    ]);
  });

  testWidgets('a refresh keeps the last relocation during a request', (tester) async {
    final key = 'reading_sync_${sha256.convert(utf8.encode("reader"))}_book';
    SharedPreferences.setMockInitialValues({
      key: jsonEncode({'id': 'book', 'hash': 'hash', 'status': 'READING',
          'run': 'run', 'revision': 1}),
    });
    final prefs = await SharedPreferences.getInstance();
    final book = Book(id: 'book', title: 'Book', filePath: 'book.epub',
        importedAt: DateTime.utc(2026));
    late LibrarySync sync;
    sync = LibrarySync(prefs, (method, path, {
      required owner, data, operationId, revision,
    }) async {
      await sync.changed(book.copyWith(lastCfi: 'first'));
      await sync.changed(book.copyWith(lastCfi: 'last'));
      return {'book': {'contentSha256': 'hash', 'revision': 1}};
    }, () => 'reader', LibraryLocalDataSourceImpl(prefs));
    await sync.connect(book);
    expect(jsonDecode(prefs.getString(key)!)['pending']['cfi'], 'last');
    await prefs.remove(key);
    await tester.pump(const Duration(seconds: 2));
  });

  test('uses the EPUB spine path and server percentage scale', () {
    const cfi = 'epubcfi(/6/4[chapter]!/4/2:8)';
    final body = progressBody(cfi, 0.0719178, 'hash',
        ['title.xhtml', 'text/chapter.xhtml'], DateTime.utc(2026));
    expect(body['percent'], 7.19);
    expect(body['locator']['href'], 'text/chapter.xhtml');
    expect(body['locator']['position'], {'scheme': 'EPUB_CFI', 'value': cfi});
    expect(body['locator']['contentHash'], 'hash');
    expect(() => progressBody(cfi, 0.1, 'hash', [], DateTime.utc(2026)),
        throwsFormatException);
  });

  test('history follows encoded cursors and keeps the selected status', () async {
    final calls = <Uri>[];
    final api = LibraryApi((method, path, {
      required owner, data, operationId, revision,
    }) async {
      expect(method, 'GET');
      expect(owner, 'reader');
      calls.add(Uri.parse(path));
      return {
        'items': [{'ordinal': calls.length}],
        if (calls.length == 1) 'nextCursor': 'a+b/c=',
      };
    }, 'reader');
    final items = await api.pages('me/reading-history', status: 'READING');
    expect(items.map((e) => e['ordinal']), [1, 2]);
    expect(calls.last.queryParameters['cursor'], 'a+b/c=');
    expect(calls.last.queryParameters['status'], 'READING');
  });
}
