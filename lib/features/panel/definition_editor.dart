import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../theme/theme_x.dart';
import '../../ui/ui.dart';
import 'panel_session.dart';

/// Inline editor for a glossary term's saved explanation. Saves through
/// [GlossaryController.edit]; keeps the user's text on failure.
class DefinitionEditor extends ConsumerStatefulWidget {
  const DefinitionEditor({
    super.key,
    required this.term,
    required this.paperId,
    required this.onSaved,
    required this.onCancel,
  });

  final GlossaryTerm term;
  final String paperId;
  final VoidCallback onSaved;
  final VoidCallback onCancel;

  @override
  ConsumerState<DefinitionEditor> createState() => _DefinitionEditorState();
}

class _DefinitionEditorState extends ConsumerState<DefinitionEditor> {
  late final TextEditingController _text;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.term.explanation);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final result = await ref
        .read(glossaryProvider(widget.paperId).notifier)
        .edit(widget.term, _text.text);
    if (!mounted) return;
    if (result is AiSuccess<GlossaryTerm>) {
      widget.onSaved();
      return;
    }
    setState(() {
      _saving = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.paper;
    final l10n = AppLocalizations.of(context);
    return Column(
      key: const ValueKey<String>('definition-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PaperTextField(
          fieldKey: const ValueKey<String>('definition-editor-field'),
          controller: _text,
          label: l10n.glossaryDefinitionLabel,
          minLines: 3,
          maxLines: 8,
          enabled: !_saving,
        ),
        if (_failed) ...<Widget>[
          const SizedBox(height: PaperSpacing.tw1_5),
          Text(
            l10n.glossaryCorrectFailed,
            key: const ValueKey<String>('definition-editor-error'),
            style: PaperTypography.caption(c).copyWith(color: PaperWeb.red400),
          ),
        ],
        const SizedBox(height: PaperSpacing.tw2),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            PaperButton.quiet(
              key: const ValueKey<String>('definition-editor-cancel'),
              label: l10n.commonCancel,
              onPressed: _saving ? null : widget.onCancel,
            ),
            const SizedBox(width: PaperSpacing.tw1),
            PaperButton.primary(
              key: const ValueKey<String>('definition-editor-save'),
              label: _saving ? l10n.commonSaving : l10n.commonSave,
              size: PaperButtonSize.xs,
              onPressed: _saving ? null : () => unawaited(_save()),
            ),
          ],
        ),
      ],
    );
  }
}
