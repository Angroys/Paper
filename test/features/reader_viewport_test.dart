import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/features/reader/reader_viewport.dart';

import '../helpers.dart';
import '../reader/reader_fakes.dart';

void main() {
  testWidgets(
    'building PdfReaderViewport with a detached controller does not throw',
    (tester) async {
      setWindowSize(tester, const Size(800, 600));
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            ...readerTestOverrides(
              papers: FakePaperRepository(paper: testPaper()),
              fakeViewport: false,
            ),
          ],
          child: testApp(
            const PdfReaderViewport(
              args: ReaderViewportArgs(
                paperId: 'p1',
                filePath: '/tmp/paper-viewport-test-missing.pdf',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await disposeTree(tester);
    },
  );
}
