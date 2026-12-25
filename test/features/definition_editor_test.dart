import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/ai/ai_providers.dart';
import 'package:paper/core/core_providers.dart';
import 'package:paper/data/data_providers.dart';
import 'package:paper/domain/domain.dart';
import 'package:paper/features/panel/notes_tab.dart';
import 'package:paper/features/panel/panel_slots.dart';
import 'package:paper/features/panel/reader_side_panel.dart';
import 'package:paper/features/reader/reader_controller.dart';
import 'package:paper/features/reader/reader_route.dart';
import 'package:paper/sync/sync_providers.dart';
import 'package:paper/ui/ui.dart';

import '../data/fakes.dart';
import '../helpers.dart';
import '../reader/reader_fakes.dart';
import 'feature_fakes.dart';

void main() {
  late FakePaperRepository papers;
  late FakeHighlightRepository highlights;
  late FakeAiService ai;
  late FakeNoteRepository notes;
  late FakeConnectivity connectivity;

  final highlight = Highlight(
    id: 'h1',
    userId: 'u1',
    paperId: 'p1',
    selectedText: 'self-attention',
    contextBefore: 'we use ',
    contextAfter: ' layers',
    pageNumber: 3,
    createdAt: DateTime.utc(2026, 10, 20),
  );

  GlossaryTerm softmax({String explanation = 'About softmax.'}) => GlossaryTerm(
    id: 'g1',
    userId: 'u1',
    paperId: 'p1',
    term: 'softmax',
    normalizedTerm: 'softmax',
    explanation: explanation,
    createdAt: DateTime.utc(2026, 10, 20, 12),
  );

  setUp(() {
    papers = FakePaperRepository(paper: testPaper());
    highlights = FakeHighlightRepository()..highlights.add(highlight);
    ai = FakeAiService();
    notes = FakeNoteRepository();
    connectivity = FakeConnectivity();
  });

  Future<ProviderContainer> pumpReader(WidgetTester tester) async {
    setWindowSize(tester, const Size(1280, 800));
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ...readerTestOverrides(papers: papers, highlights: highlights),
          readerPanelSlotsProvider.overrideWithValue(appReaderPanelSlots),
          aiServiceProvider.overrideWithValue(ai),
          noteRepositoryProvider.overrideWithValue(notes),
          connectivityServiceProvider.overrideWithValue(connectivity),
          syncServiceProvider.overrideWithValue(FakeSyncService()),
          noteIdFactoryProvider.overrideWithValue(() => 'n1'),
        ],
        child: testApp(const ReaderRouteHost(paperId: 'p1')),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(ReaderRouteHost)),
    );
  }

  ReaderController ctrl(ProviderContainer c) =>
      c.read(readerControllerProvider('p1').notifier);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder editor() => find.byKey(const ValueKey<String>('definition-editor'));
  final fieldKey = const ValueKey<String>('definition-editor-field');
  final saveKey = const ValueKey<String>('definition-editor-save');
  final cancelKey = const ValueKey<String>('definition-editor-cancel');

  Future<void> openEditor(WidgetTester tester, ProviderContainer c) async {
    ctrl(c).openPanel(ReaderPanelTab.glossary);
    await settle(tester);
    await tester.tap(find.text('softmax'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('glossary-correct')));
    await settle(tester);
    expect(editor(), findsOneWidget);
  }

  testWidgets('Correct this saves the edited definition', (tester) async {
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    final c = await pumpReader(tester);
    await openEditor(tester, c);
    expect(find.text('About softmax.'), findsOneWidget);

    await tester.enterText(
      find.byKey(fieldKey),
      'Scores become probabilities.',
    );
    await tester.tap(find.byKey(saveKey));
    await settle(tester);

    expect(ai.edits.single, ('g1', 'Scores become probabilities.'));
    expect(editor(), findsNothing);
    expect(find.text('Scores become probabilities.'), findsOneWidget);
    expect(find.text('About softmax.'), findsNothing);
  });

  testWidgets('Cancel closes the editor without saving', (tester) async {
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    final c = await pumpReader(tester);
    await openEditor(tester, c);

    await tester.enterText(find.byKey(fieldKey), 'Discard me.');
    await tester.tap(find.byKey(cancelKey));
    await settle(tester);

    expect(ai.edits, isEmpty);
    expect(editor(), findsNothing);
    expect(find.text('About softmax.'), findsOneWidget);
    expect(find.text('Discard me.'), findsNothing);
  });

  testWidgets('failure keeps the text and shows the error', (tester) async {
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    ai.onUpdateGlossaryExplanation = (_, _) =>
        const AiFailure<GlossaryTerm>('boom');
    final c = await pumpReader(tester);
    await openEditor(tester, c);

    await tester.enterText(find.byKey(fieldKey), 'Keep this text.');
    await tester.tap(find.byKey(saveKey));
    await settle(tester);

    expect(editor(), findsOneWidget);
    expect(find.text('Keep this text.'), findsOneWidget);
    expect(
      find.text('Couldn’t save your correction. Try again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<PaperButton>(find.byKey(saveKey)).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<PaperButton>(find.byKey(cancelKey)).onPressed,
      isNotNull,
    );
  });

  testWidgets('buttons are disabled while saving', (tester) async {
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    final pending = Completer<AiResult<GlossaryTerm>>();
    ai.onUpdateGlossaryExplanation = (_, _) => pending.future;
    final c = await pumpReader(tester);
    await openEditor(tester, c);

    await tester.enterText(find.byKey(fieldKey), 'Saved later.');
    await tester.tap(find.byKey(saveKey));
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);
    expect(tester.widget<PaperButton>(find.byKey(saveKey)).onPressed, isNull);
    expect(tester.widget<PaperButton>(find.byKey(cancelKey)).onPressed, isNull);

    pending.complete(
      AiSuccess<GlossaryTerm>(softmax(explanation: 'Saved later.')),
    );
    await settle(tester);
    expect(editor(), findsNothing);
    expect(find.text('Saved later.'), findsOneWidget);
  });

  testWidgets('an open ExplanationCard shows the corrected definition', (
    tester,
  ) async {
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    ai.onExplain = (_) => AiSuccess<Explanation>(
      Explanation(
        term: 'self-attention',
        explanation: 'About softmax.',
        createdAt: DateTime.utc(2026, 10, 20),
        paperId: 'p1',
        glossaryTermId: 'g1',
      ),
    );
    final c = await pumpReader(tester);
    ctrl(c).explainHighlight(highlight);
    await settle(tester);
    expect(find.text('About softmax.'), findsOneWidget);

    await openEditor(tester, c);
    await tester.enterText(find.byKey(fieldKey), 'Corrected definition.');
    await tester.tap(find.byKey(saveKey));
    await settle(tester);

    ctrl(c).openPanel(ReaderPanelTab.explanation);
    await settle(tester);
    expect(find.text('Corrected definition.'), findsOneWidget);
    expect(find.text('About softmax.'), findsNothing);
  });

  testWidgets('Correct this is hidden offline', (tester) async {
    connectivity.online = false;
    ai.glossaryResult = AiSuccess<List<GlossaryTerm>>(<GlossaryTerm>[
      softmax(),
    ]);
    final c = await pumpReader(tester);
    ctrl(c).openPanel(ReaderPanelTab.glossary);
    await settle(tester);
    await tester.tap(find.text('softmax'));
    await settle(tester);
    expect(
      find.byKey(const ValueKey<String>('glossary-correct')),
      findsNothing,
    );
  });
}
