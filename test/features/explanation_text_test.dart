import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/features/panel/explanation_text.dart';

import '../helpers.dart';

void main() {
  group('splitExplanationText', () {
    test('first paragraph is formal, second is plain', () {
      const formal = r'A formal definition with $x^2$ TeX.';
      const plain = 'A plain everyday explanation. More details here.';
      final parts = splitExplanationText('$formal\n\n$plain');
      expect(parts.formal, formal);
      expect(parts.plain, plain);
      expect(parts.short, 'A plain everyday explanation.');
      expect(parts.hasMore, isTrue);
    });

    test('one paragraph is plain with no formal part', () {
      final parts = splitExplanationText('Only one paragraph here.');
      expect(parts.plain, 'Only one paragraph here.');
      expect(parts.formal, isEmpty);
      expect(parts.short, 'Only one paragraph here.');
      expect(parts.hasMore, isFalse);
    });

    test('one long paragraph keeps formal empty and cuts short', () {
      final parts = splitExplanationText('First sentence. Second sentence.');
      expect(parts.formal, isEmpty);
      expect(parts.plain, 'First sentence. Second sentence.');
      expect(parts.short, 'First sentence.');
      expect(parts.hasMore, isTrue);
    });

    test('abbreviations do not end the short sentence', () {
      final parts = splitExplanationText(
        'Formal.\n\n'
        'Use this method, e.g. in vision, i.e. image tasks, per Fig. 2. '
        'Smith et al. proposed it. It works well.',
      );
      expect(
        parts.short,
        'Use this method, e.g. in vision, i.e. image tasks, per Fig. 2.',
      );
    });

    test('et al. inside a sentence is not a sentence end', () {
      final parts = splitExplanationText(
        'Formal.\n\nSmith et al. proposed it. It works well.',
      );
      expect(parts.short, 'Smith et al. proposed it.');
    });

    test('decimals do not end the short sentence', () {
      final parts = splitExplanationText(
        'Formal.\n\nThe value is around 3.14 in practice. Next sentence.',
      );
      expect(parts.short, 'The value is around 3.14 in practice.');
    });

    test('no sentence end makes short the whole plain paragraph', () {
      final parts = splitExplanationText('Formal.\n\nNo ending here at all');
      expect(parts.short, 'No ending here at all');
    });

    test('empty and whitespace text give empty parts', () {
      final parts = splitExplanationText('  \n\n  ');
      expect(parts.plain, isEmpty);
      expect(parts.formal, isEmpty);
      expect(parts.short, isEmpty);
      expect(parts.hasMore, isFalse);
    });
  });

  group('ExplanationText', () {
    const style = TextStyle(fontSize: 14);
    const formal = 'Formal first paragraph. Still formal.';
    const plain = 'Plain first sentence. Plain second sentence.';
    const text = '$formal\n\n$plain';

    testWidgets('collapsed by default, expands, collapses again', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(text: text, style: style),
          ),
        ),
      );

      expect(find.text('Plain first sentence.'), findsOneWidget);
      expect(find.text(plain), findsNothing);
      expect(find.text(formal), findsNothing);
      expect(find.text('Show more'), findsOneWidget);
      expect(find.text('IN EVERYDAY TERMS'), findsNothing);
      expect(find.text('PRECISE DEFINITION'), findsNothing);

      await tester.tap(find.text('Show more'));
      await tester.pump();

      expect(find.text('Show less'), findsOneWidget);
      expect(find.text(plain), findsOneWidget);
      expect(find.text(formal), findsOneWidget);

      await tester.tap(find.text('Show less'));
      await tester.pump();

      expect(find.text('Show more'), findsOneWidget);
      expect(find.text('Plain first sentence.'), findsOneWidget);
      expect(find.text(plain), findsNothing);
    });

    testWidgets('headings sit over the right paragraphs', (tester) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(text: text, style: style),
          ),
        ),
      );
      await tester.tap(find.text('Show more'));
      await tester.pump();

      final analogy = find.text('IN EVERYDAY TERMS');
      final formalHeading = find.text('PRECISE DEFINITION');
      final plainText = find.text(plain);
      final formalText = find.text(formal);
      expect(analogy, findsOneWidget);
      expect(formalHeading, findsOneWidget);
      expect(plainText, findsOneWidget);
      expect(formalText, findsOneWidget);

      final yAnalogy = tester.getTopLeft(analogy).dy;
      final yPlain = tester.getTopLeft(plainText).dy;
      final yFormalHeading = tester.getTopLeft(formalHeading).dy;
      final yFormal = tester.getTopLeft(formalText).dy;
      expect(yAnalogy, lessThan(yPlain));
      expect(yPlain, lessThan(yFormalHeading));
      expect(yFormalHeading, lessThan(yFormal));
    });

    testWidgets('one short sentence shows no button', (tester) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(
              text: 'Just one short sentence.',
              style: style,
            ),
          ),
        ),
      );
      expect(find.text('Just one short sentence.'), findsOneWidget);
      expect(find.text('Show more'), findsNothing);
      expect(find.text('Show less'), findsNothing);
    });

    testWidgets('one longer paragraph expands without headings', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(text: plain, style: style),
          ),
        ),
      );
      expect(find.text('Plain first sentence.'), findsOneWidget);
      await tester.tap(find.text('Show more'));
      await tester.pump();
      expect(find.text(plain), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      expect(find.text('IN EVERYDAY TERMS'), findsNothing);
      expect(find.text('PRECISE DEFINITION'), findsNothing);
    });

    testWidgets('expanded state resets when text changes', (tester) async {
      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(text: text, style: style),
          ),
        ),
      );
      await tester.tap(find.text('Show more'));
      await tester.pump();
      expect(find.text('Show less'), findsOneWidget);

      await tester.pumpWidget(
        testApp(
          const Scaffold(
            body: ExplanationText(
              text: 'New formal.\n\nNew plain sentence. More.',
              style: style,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Show more'), findsOneWidget);
      expect(find.text('New plain sentence.'), findsOneWidget);
      expect(find.text('New plain sentence. More.'), findsNothing);
    });
  });
}
