import '../entities/book.dart';

class SyncConflict implements Exception {
  const SyncConflict();
}

class RestartIncomplete implements Exception {
  const RestartIncomplete();
}

typedef ReadingEntry = ({
  String title, String status, DateTime started, int ordinal,
  String id, int revision, bool current, double? percent,
});

typedef AccountBook = ({
  String id, String title, int revision, String? status,
  String? runId, int? runRevision,
});

typedef ReadingOverview = ({
  List<AccountBook> catalog,
  int books, int finished, int reading, List<ReadingEntry> entries,
});

abstract interface class ReadingRepository {
  bool linked(Book book);
  Future<Book> connect(Book book, {bool open = false, bool useServer = false});
  Future<ReadingOverview> history(String status);
  Future<void> startAgain(AccountBook book);
  Future<void> deleteFromAccount(AccountBook book);
  Future<void> changeStatus(ReadingEntry entry, String status);
}
