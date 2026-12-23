String normalizePassage(String value) => value
    .replaceAll(RegExp(r'[\u00ad\u200b\ufeff]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String? sentenceContaining(String page, String selection, {int? offset}) {
  final text = normalizePassage(page);
  final selected = normalizePassage(selection);
  if (selected.isEmpty) return null;
  final matches = RegExp(RegExp.escape(selected), caseSensitive: false)
      .allMatches(text).toList();
  if (matches.isEmpty) return null;
  if (offset == null && matches.length > 1) return null;
  final anchor = offset ?? 0;
  final match = matches.reduce((a, b) =>
      (a.start - anchor).abs() <= (b.start - anchor).abs() ? a : b);

  final ends = RegExp(r'''[.!?…。！？]+[»”"’')\]]*''');
  final abbreviation = RegExp(
    r'(?:^|\s)(?:mr|mrs|ms|dr|prof|sr|jr|st|e\.g|i\.e|г|ул|им|рис|стр|т\.е|т\.д)$',
    caseSensitive: false,
  );
  var start = 0;
  var end = text.length;
  for (final stop in ends.allMatches(text)) {
    if (stop.end < text.length &&
        !RegExp(r'''[\sA-ZА-ЯЁ«“"—–]''').hasMatch(text[stop.end]) &&
        !RegExp(r'[。！？]').hasMatch(stop[0]!)) {
      continue;
    }
    if (stop[0] == '.' && abbreviation.hasMatch(text.substring(0, stop.start))) {
      continue;
    }
    if (stop.end <= match.start) {
      start = stop.end;
    } else if (stop.end >= match.end) {
      end = stop.end;
      break;
    }
  }
  return text.substring(start, end).trim();
}
