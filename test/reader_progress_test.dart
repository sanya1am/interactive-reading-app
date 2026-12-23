import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/core/utils/result.dart';
import 'package:interactive_reading_app/features/library/domain/entities/book.dart';
import 'package:interactive_reading_app/features/library/domain/usecases/update_reading_progress.dart';
import 'package:interactive_reading_app/features/reader/domain/entities/reader_document.dart';
import 'package:interactive_reading_app/features/reader/domain/usecases/open_book.dart';
import 'package:interactive_reading_app/features/reader/presentation/viewmodels/reader_view_model.dart';

class _Open implements OpenBook {
  @override
  Future<Result<ReaderDocument>> call({
    required String bookId,
    required String filePath,
    required String title,
    String? author,
    double initialProgress = 0,
    String? initialCfi,
  }) async => Success(ReaderDocument(
    bookId: bookId,
    filePath: filePath,
    title: title,
    initialProgress: initialProgress,
    initialCfi: initialCfi,
  ));
}

class _Save implements UpdateReadingProgress {
  final writes = <(String?, double)>[];
  final firstWrite = Completer<void>();

  @override
  Future<Result<void>> call({
    required String bookId,
    required double progress,
    String? lastCfi,
    int? lastPageIndex,
  }) async {
    writes.add((lastCfi, progress));
    if (writes.length == 1) await firstWrite.future;
    return const Success(null);
  }
}

void main() {
  test('quick exit waits for the last page before EPUB indexing finishes', () async {
    final save = _Save();
    final model = ReaderViewModel(openBook: _Open(), updateReadingProgress: save);
    addTearDown(model.dispose);
    await model.open(Book(
      id: '1',
      title: 'Book',
      filePath: 'book.epub',
      importedAt: DateTime(2026),
      lastCfi: 'saved',
      readingProgress: 0.4,
    ));
    model.onViewerLoaded();
    await model.onRelocated(progress: 0, startCfi: 'cover', locationsReady: false);
    expect(model.currentCfi, 'saved');
    expect(save.writes, isEmpty);

    model.onPageTurn();
    final first = model.onRelocated(progress: 0, startCfi: 'p2', locationsReady: false);
    final second = model.onRelocated(progress: 0, startCfi: 'p3', locationsReady: false);
    var exited = false;
    final exit = model.saveProgressOnExit().then((_) => exited = true);
    await Future<void>.delayed(Duration.zero);
    expect(exited, isFalse);
    save.firstWrite.complete();
    await exit;
    expect(save.writes.last, ('p3', 0.4));
    await Future.wait([first, second]);

    await model.onRelocated(progress: 0.42, startCfi: 'p3');
    expect(save.writes.last, ('p3', 0.42));
  });
}
