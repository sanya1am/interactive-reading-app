typedef Phrase = ({
  String text, String translation, String explanation, String context,
  String title, String author, String? bookId,
});

typedef SavedPhrase = ({String id, int revision, Phrase phrase});

bool matches(Phrase a, Phrase b) =>
    a.text.trim() == b.text.trim() &&
    a.translation.trim() == b.translation.trim() &&
    (a.bookId != null && b.bookId != null
        ? a.bookId == b.bookId
        : a.title == b.title && a.author == b.author);

abstract interface class TranslationRepository {
  bool get guest;
  Future<List<SavedPhrase>> list({bool refresh = false});
  Future<SavedPhrase> save(Phrase phrase, {SavedPhrase? fromGuest});
  Future<void> remove(SavedPhrase item);
}
