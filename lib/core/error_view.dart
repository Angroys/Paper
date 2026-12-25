import 'package:flutter/widgets.dart';

import '../theme/paper_tokens.dart';

const String kErrorViewMessage =
    'This part of the page could not be shown. '
    'Go back and open the paper again.';

class PaperErrorView extends StatelessWidget {
  const PaperErrorView({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: PaperWeb.gray950,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            kErrorViewMessage,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: PaperWeb.gray300,
              fontSize: 14,
              height: 1.5,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

void installErrorView() {
  ErrorWidget.builder = (FlutterErrorDetails details) => const PaperErrorView();
}
