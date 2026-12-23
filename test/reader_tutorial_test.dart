import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_reading_app/features/reader/presentation/widgets/reader_tutorial.dart';

void main() {
  testWidgets('tutorial actions, navigation and skip on a small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(340, 570));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => showDialog<void>(
          context: context, builder: (_) => const ReaderTutorial(),
        ),
        child: const Text('Open'),
      ))),
    ));

    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Open');
    final sample = find.text('At dusk, the lighthouse lit up above the bay.');
    expect(find.textContaining('Let’s select'), findsOneWidget);
    Future<void> selectWord() async {
      await tester.longPressAt(tester.getTopLeft(sample) + const Offset(54, 14));
      await tester.pumpAndSettle();
      expect(find.text('Translate'), findsOneWidget);
    }

    await selectWord();
    final spans = (tester.widget<Text>(sample).textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.singleWhere((span) => span.style?.backgroundColor != null).text,
        'the lighthouse lit up');
    await tester.tapAt(tester.getBottomRight(sample) + const Offset(-8, 40));
    await tester.pumpAndSettle();
    expect(find.text('Translate'), findsNothing);
    await selectWord();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Translate'), findsNothing);
    await selectWord();
    await tester.tapAt(tester.getTopLeft(sample) + const Offset(12, 14));
    await tester.pumpAndSettle();
    expect(find.text('Translate'), findsNothing);
    await selectWord();
    await tap('Translate');
    expect(find.text('Translation and explanation'), findsOneWidget);
    await tap('Back');
    await tap('Next');
    await tap('Next');
    await tap('Create illustration');
    expect(find.bySemanticsLabel('A lighthouse above the bay at dusk'), findsOneWidget);
    await tap('Next');
    await tap('Save to dictionary');
    expect(find.text('Saved'), findsOneWidget);
    await tap('Start reading');
    expect(find.byType(ReaderTutorial), findsNothing);
    await tap('Open');
    await tap('Skip');
    expect(find.byType(ReaderTutorial), findsNothing);
  });
}
