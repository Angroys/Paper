import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/ai/ai_providers.dart';
import 'package:paper/core/core_providers.dart';
import 'package:paper/data/data_providers.dart';
import 'package:paper/domain/domain.dart';
import 'package:paper/features/panel/glossary_export.dart';
import 'package:paper/features/panel/glossary_tab.dart';
import 'package:paper/features/panel/reader_side_panel.dart';
import 'package:paper/features/panel/term_source.dart';

import '../data/fakes.dart';
import '../helpers.dart';
import '../reader/reader_fakes.dart';
import 'feature_fakes.dart';

void main() {
  Highlight makeHighlight({
    String id = 'h1',
    String selectedText = 'self-attention',
    String? contextBefore = 'We use ',
    String? contextAfter = ' layers. Next one.',
    int? pageNumber = 3,
  }) => Highlight(
    id: id,
    userId: 'u1',
    paperId: 'p1',
    selectedText: selectedText,
    contextBefore: contextBefore,
    contextAfter: contextAfter,
    pageNumber: pageNumber,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  GlossaryTerm makeTerm(
    String id,
    String term, {
    String? highlightId,
    String explanation = 'Plain words.',
  }) => GlossaryTerm(
    id: id,
    userId: 'u1',
    paperId: 'p1',
    highlightId: highlightId,
    term: term,
    normalizedTerm: term.toLowerCase(),
    explanation: explanation,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  group('buildSourceSentence', () {
    test('picks the sentence around the term and collapses whitespace', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'First sentence.   We use ',
          selectedText: 'softmax',
          contextAfter: ' layers.\nLast sentence.',
        ),
      );
      expect(sentence, 'We use softmax layers.');
    });

    test('joins words hyphenated across lines', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'The trans-\nformer   uses\n',
          selectedText: 'softmax',
          contextAfter: ' layers.',
        ),
      );
      expect(sentence, 'The transformer uses softmax layers.');
    });

    test('keeps figure and table references and does not end at Fig.', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'As shown in Fig. 2 and Table 1, ',
          selectedText: 'attention',
          contextAfter: ' improves accuracy. More text.',
        ),
      );
      expect(
        sentence,
        'As shown in Fig. 2 and Table 1, attention improves accuracy.',
      );
    });

    test('uses the highlighted occurrence when the term repeats', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'Attention is old. Here we scale ',
          selectedText: 'attention',
          contextAfter: ' by depth. Then attention ends.',
        ),
      );
      expect(sentence, 'Here we scale attention by depth.');
      final repeated = buildSourceSentence(
        makeHighlight(
          contextBefore: 'Plain softmax is slow. Our ',
          selectedText: 'softmax',
          contextAfter: ' is fast.',
        ),
      );
      expect(repeated, 'Our softmax is fast.');
    });

    test('does not cut at et al., e.g. or decimals', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'Old text. Vaswani et al. (2017) use, e.g. 0.1 ',
          selectedText: 'dropout',
          contextAfter: ' in Fig. 3. More.',
        ),
      );
      expect(
        sentence,
        'Vaswani et al. (2017) use, e.g. 0.1 dropout in Fig. 3.',
      );
    });

    test('joins words split across stored lines, keeps "pre- and post-"', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: 'We compare pre- and post-norm atten- tion with ',
          selectedText: 'softmax',
          contextAfter: '.',
        ),
      );
      expect(sentence, 'We compare pre- and post-norm attention with softmax.');
    });

    test('caps long sentences around the term at 240 characters', () {
      final sentence = buildSourceSentence(
        makeHighlight(
          contextBefore: '${List<String>.filled(60, 'before').join(' ')} ',
          selectedText: 'target',
          contextAfter: ' ${List<String>.filled(60, 'after').join(' ')}.',
        ),
      );
      expect(sentence.length, lessThanOrEqualTo(240));
      expect(sentence, contains('target'));
      expect(sentence, startsWith('…'));
      expect(sentence, endsWith('…'));
    });
  });

  group('buildGlossaryMarkdown', () {
    test('writes title, term, explanation, quote and source', () {
      final term = makeTerm(
        'g1',
        'self-attention',
        highlightId: 'h1',
        explanation: 'Plain words.',
      );
      final markdown = buildGlossaryMarkdown(
        paperTitle: 'Attention Is All You Need',
        terms: <GlossaryTerm>[term],
        highlights: <String, Highlight>{'h1': makeHighlight()},
      );
      expect(
        markdown,
        '# Attention Is All You Need\n\n'
        '## self-attention\n'
        'Plain words.\n\n'
        '> We use self-attention layers.\n\n'
        'Source: Attention Is All You Need, page 3',
      );
    });

    test('leaves out source lines when unknown', () {
      final linked = makeTerm('g1', 'softmax', highlightId: 'missing');
      final plain = makeTerm('g2', 'attention', explanation: 'An idea.');
      final markdown = buildGlossaryMarkdown(
        paperTitle: 'A Paper',
        terms: <GlossaryTerm>[linked, plain],
      );
      expect(markdown, contains('# A Paper'));
      expect(markdown, contains('## softmax'));
      expect(markdown, contains('## attention\nAn idea.'));
      expect(markdown, isNot(contains('>')));
      expect(markdown, isNot(contains('Source:')));
    });

    test('omits the source line when the highlight has no page', () {
      final term = makeTerm('g1', 'softmax', highlightId: 'h1');
      final markdown = buildGlossaryMarkdown(
        paperTitle: 'A Paper',
        terms: <GlossaryTerm>[term],
        highlights: <String, Highlight>{'h1': makeHighlight(pageNumber: null)},
      );
      expect(markdown, contains('> We use self-attention layers.'));
      expect(markdown, isNot(contains('Source:')));
    });
  });

  group('glossary widgets', () {
    late FakeAiService ai;
    late FakeHighlightRepository highlights;
    late FakePaperRepository papers;

    setUp(() {
      ai = FakeAiService();
      highlights = FakeHighlightRepository();
      papers = FakePaperRepository(paper: testPaper());
    });

    Future<void> pumpGlossary(
      WidgetTester tester,
      ReaderPanelContext panel,
    ) async {
      setWindowSize(tester, const Size(600, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            aiServiceProvider.overrideWithValue(ai),
            highlightRepositoryProvider.overrideWithValue(highlights),
            paperRepositoryProvider.overrideWithValue(papers),
            connectivityServiceProvider.overrideWithValue(FakeConnectivity()),
          ],
          child: testApp(Scaffold(body: GlossaryTab(panel: panel))),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
    }

    ReaderPanelContext panelWith(void Function(Highlight) onJump) =>
        ReaderPanelContext(
          paperId: 'p1',
          currentPage: 1,
          onJumpToHighlight: onJump,
          onJumpToPage: (_) {},
          onClose: () {},
        );

    testWidgets('Go to source jumps to the linked highlight', (tester) async {
      final highlight = makeHighlight();
      highlights.highlights.add(highlight);
      ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
        makeTerm('g1', 'self-attention', highlightId: 'h1'),
      ]);
      final jumped = <Highlight>[];
      await pumpGlossary(tester, panelWith(jumped.add));

      await tester.tap(find.text('self-attention'));
      await tester.pumpAndSettle();
      expect(find.text('We use self-attention layers.'), findsOneWidget);
      expect(find.text('Go to source, page 3'), findsOneWidget);

      await tester.tap(find.text('Go to source, page 3'));
      await tester.pump();
      expect(jumped, <Highlight>[highlight]);
    });

    testWidgets('no linked highlight shows no quote or source button', (
      tester,
    ) async {
      ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
        makeTerm('g1', 'softmax'),
      ]);
      await pumpGlossary(tester, panelWith((_) {}));

      await tester.tap(find.text('softmax'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Go to source'), findsNothing);
      expect(find.text('We use self-attention layers.'), findsNothing);
    });

    testWidgets('Copy glossary puts Markdown on the clipboard', (tester) async {
      highlights.highlights.add(makeHighlight());
      ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
        makeTerm('g1', 'self-attention', highlightId: 'h1'),
      ]);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpGlossary(tester, panelWith((_) {}));

      expect(find.byKey(const ValueKey<String>('glossary-copy')), findsOne);
      await tester.tap(find.byKey(const ValueKey<String>('glossary-copy')));
      await tester.pumpAndSettle();
      expect(
        copied,
        '# Attention Is All You Need\n\n'
        '## self-attention\n'
        'Plain words.\n\n'
        '> We use self-attention layers.\n\n'
        'Source: Attention Is All You Need, page 3',
      );
      expect(find.text('Glossary copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
