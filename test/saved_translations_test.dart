import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/features/ai_analysis/data/repositories/saved_translations.dart';
import 'package:interactive_reading_app/features/ai_analysis/domain/repositories/translation_repository.dart';
import 'package:interactive_reading_app/features/ai_analysis/presentation/views/dictionary_page.dart';
import 'package:interactive_reading_app/features/ai_analysis/presentation/widgets/translation_heart.dart';
import 'package:interactive_reading_app/features/library/data/datasources/library_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const Phrase phrase = (
    text: 'a quiet morning', translation: 'тихое утро', context: 'It was a quiet morning.',
    explanation: 'Описание утра', title: 'Book', author: 'Author', bookId: null,
  );
  late SharedPreferences prefs;
  late SavedTranslations guest;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    guest = SavedTranslations(prefs, null);
  });

  testWidgets('heart stores a guest phrase and removes it', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: TranslationHeart(repository: guest, phrase: phrase),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.favorite_border));
    await tester.pumpAndSettle();
    expect((await SavedTranslations(prefs, null).list()).single.phrase, phrase);
    expect((await guest.save(phrase)).id, (await guest.list()).single.id);
    await tester.tap(find.byIcon(Icons.favorite));
    await tester.pumpAndSettle();
    expect(await SavedTranslations(prefs, null).list(), isEmpty);
  });

  testWidgets('failed import keeps guest data, retry confirms server copy', (tester) async {
    final local = await guest.save(phrase);
    var fail = true;
    final rows = <Json>[];
    final api = LibraryApi((method, path, {
      required owner, data, operationId, revision,
    }) async {
      expect(owner, 'reader');
      if (method == 'GET') return {'items': rows};
      expect(operationId, isNotEmpty);
      if (method == 'POST') {
        expect(path, '/api/v1/me/saved-translations/import');
        if (fail) throw StateError('offline');
        rows.add({...data!, 'revision': 7, 'bookSnapshot': data['sourceMetadata']});
      } else {
        expect(method, 'DELETE');
        expect(path, '/api/v1/me/saved-translations/${local.id}');
        expect(revision, 7);
        rows.clear();
      }
      return null;
    }, 'reader');
    final remote = SavedTranslations(prefs, api);
    await tester.pumpWidget(MaterialApp(home: DictionaryPage(repository: remote, local: guest)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Import guest phrases'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.cloud_upload_outlined));
    await tester.pumpAndSettle();
    expect(await guest.list(), [local]);
    fail = false;
    await tester.tap(find.byIcon(Icons.cloud_upload_outlined));
    await tester.pumpAndSettle();
    expect(await guest.list(), isEmpty);
    expect(find.text(phrase.translation), findsOneWidget);
    await tester.tap(find.byIcon(Icons.favorite));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(rows, isEmpty);
  });
}
