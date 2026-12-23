import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/features/reader/domain/sentence.dart';

void main() {
  test('uses the selected occurrence when a word repeats', () {
    const page = 'The fox slept. The fox ran away.';
    expect(sentenceContaining(page, 'fox', offset: page.lastIndexOf('fox')),
        'The fox ran away.');
  });

  test('handles quotes, missing spaces and abbreviations', () {
    expect(sentenceContaining('«Кто там?»Он открыл дверь.', 'дверь'),
        'Он открыл дверь.');
    expect(sentenceContaining('He left. Dr. Watson stayed.', 'Watson'),
        'Dr. Watson stayed.');
  });

  test('keeps the visible fragment at a page break', () {
    expect(sentenceContaining('Готово! Потом он\n  вышел из', 'он вышел'),
        'Потом он вышел из');
  });

  test('ignores soft hyphens and does not split decimals', () {
    expect(sentenceContaining('Done. It cost 3.50 dol\u00adlars.', 'dollars'),
        'It cost 3.50 dollars.');
  });
}
