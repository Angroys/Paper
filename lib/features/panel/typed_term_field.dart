import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../ui/ui.dart';
import '../reader/reader_controller.dart';
import 'panel_session.dart';

const int kTypedTermMaxChars = 200;

/// Explain for PDFs without selectable text: the reader types the term.
class TypedTermField extends ConsumerStatefulWidget {
  const TypedTermField({super.key, required this.paperId});

  static const Key fieldKey = ValueKey<String>('typed-term-field');
  static const Key submitKey = ValueKey<String>('typed-term-explain');

  final String paperId;

  @override
  ConsumerState<TypedTermField> createState() => _TypedTermFieldState();
}

class _TypedTermFieldState extends ConsumerState<TypedTermField> {
  final TextEditingController _term = TextEditingController();

  @override
  void dispose() {
    _term.dispose();
    super.dispose();
  }

  void _submit() {
    final term = _term.text.trim();
    if (term.isEmpty) return;
    _term.clear();
    unawaited(
      ref
          .read(explanationStackProvider(widget.paperId).notifier)
          .explain(
            ExplanationRequest(
              term: term,
              paperTitle: ref
                  .read(readerControllerProvider(widget.paperId))
                  .paper
                  ?.title,
              paperId: widget.paperId,
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PaperSpacing.tw4,
        PaperSpacing.tw4,
        PaperSpacing.tw4,
        0,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: PaperTextField(
              fieldKey: TypedTermField.fieldKey,
              controller: _term,
              hintText: l10n.explanationTypeTerm,
              semanticLabel: l10n.explanationTypeTerm,
              textInputAction: TextInputAction.done,
              inputFormatters: <TextInputFormatter>[
                LengthLimitingTextInputFormatter(kTypedTermMaxChars),
              ],
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(width: PaperSpacing.tw2),
          PaperButton.secondary(
            key: TypedTermField.submitKey,
            label: l10n.selectionExplain,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
