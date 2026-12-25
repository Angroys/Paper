import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/core/error_view.dart';

class _Throwing extends StatelessWidget {
  const _Throwing();

  @override
  Widget build(BuildContext context) {
    throw StateError('RAW_BOOM_TEXT');
  }
}

void main() {
  testWidgets('build errors show the friendly message, not the raw error', (
    tester,
  ) async {
    final previous = ErrorWidget.builder;
    installErrorView();
    try {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: _Throwing())),
      );
      expect(tester.takeException(), isA<StateError>());
      expect(find.text(kErrorViewMessage), findsOneWidget);
      expect(find.textContaining('RAW_BOOM_TEXT'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
    } finally {
      ErrorWidget.builder = previous;
    }
  });

  testWidgets('PaperErrorView needs no theme, locale or directionality', (
    tester,
  ) async {
    await tester.pumpWidget(const PaperErrorView());
    expect(tester.takeException(), isNull);
    expect(find.text(kErrorViewMessage), findsOneWidget);
  });
}
