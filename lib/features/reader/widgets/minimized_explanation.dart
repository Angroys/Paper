import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/paper_tokens.dart';
import '../../../theme/theme_x.dart';
import '../../../ui/ui.dart';

/// The floating explanation folded to one row, so the page and its figures
/// stay readable. Tapping the row opens the explanation again.
class MinimizedExplanation extends StatelessWidget {
  const MinimizedExplanation({
    super.key,
    required this.term,
    required this.width,
    required this.onExpand,
    required this.onClose,
  });

  static const Key rowKey = ValueKey<String>('minimized-explanation');

  final String term;
  final double width;
  final VoidCallback onExpand;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: rowKey,
      width: width,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: PaperSpacing.tw3),
      decoration: BoxDecoration(
        color: PaperWeb.gray950,
        border: Border.all(color: PaperWeb.gray800),
        borderRadius: PaperRadii.borderLg,
        boxShadow: PaperElevation.shadowXl,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onExpand,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  term,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PaperTypography.cardTitle(context.paper),
                ),
              ),
            ),
          ),
          const SizedBox(width: PaperSpacing.tw2),
          PaperIconButton(
            size: PaperIconButtonSize.s24,
            tooltip: l10n.explanationExpand,
            icon: const PaperIcon(PaperIcons.chevronDown, quarterTurns: 2),
            onPressed: onExpand,
          ),
          const SizedBox(width: PaperSpacing.tw1),
          PaperIconButton(
            size: PaperIconButtonSize.s24,
            tooltip: l10n.commonClose,
            icon: const PaperCloseGlyph(),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
