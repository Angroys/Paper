import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../theme/theme_x.dart';
import '../../ui/ui.dart';

const int kTermSourceMaxChars = 240;

int? highlightPageNumber(Highlight highlight) =>
    highlight.position?.pageNumber ?? highlight.pageNumber;

// Marks the highlighted text while the surrounding text is cleaned up, so
// the right occurrence is found when a term appears more than once.
const String _open = '\u0001';
const String _close = '\u0002';

/// Collapses whitespace and joins words split over two lines. Stored context
/// already has its line breaks turned into spaces, so "atten- tion" is joined
/// too, but "pre- and post-training" is left alone.
String _normalizeText(String text) => text
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(
      RegExp(r'([a-z])- (?!and\b|or\b|to\b)([a-z])'),
      (m) => '${m[1]}${m[2]}',
    )
    .trim();

final RegExp _abbreviation = RegExp(
  r'(?:^|[\s(\[])(?:figs?|tabs?|eqs?|secs?|refs?|al|cf|vs|no|approx|resp|'
  r'e\.g|i\.e)$',
  caseSensitive: false,
);

bool _isSentenceEnd(String text, int index) {
  final ch = text[index];
  if (ch != '.' && ch != '!' && ch != '?') return false;
  // "3.14", "e.g." and "arxiv.org" have no space after the dot.
  if (index + 1 < text.length && !' )"”’]'.contains(text[index + 1])) {
    return false;
  }
  return ch != '.' || !_abbreviation.hasMatch(text.substring(0, index));
}

String _capAroundTerm(
  String sentence,
  int termStart,
  int termEnd,
  int maxChars,
) {
  if (sentence.length <= maxChars) return sentence;
  final center = (termStart + termEnd) ~/ 2;
  final usable = maxChars > 2 ? maxChars - 2 : maxChars;
  var start = (center - usable ~/ 2).clamp(0, sentence.length - usable);
  var end = start + usable;
  if (start > 0) {
    final space = sentence.indexOf(' ', start);
    if (space != -1 && space < termStart && space - start <= 16) {
      start = space + 1;
    }
  }
  if (end < sentence.length) {
    final space = sentence.lastIndexOf(' ', end);
    if (space != -1 && space >= termEnd && end - space <= 16) {
      end = space;
    }
  }
  final leading = start > 0 ? '…' : '';
  final trailing = end < sentence.length ? '…' : '';
  var result = '$leading${sentence.substring(start, end).trim()}$trailing';
  if (result.length > maxChars) result = result.substring(0, maxChars);
  return result;
}

String buildSourceSentence(
  Highlight highlight, {
  int maxChars = kTermSourceMaxChars,
}) {
  final marked = _normalizeText(
    '${highlight.contextBefore ?? ''}$_open${highlight.selectedText}$_close'
    '${highlight.contextAfter ?? ''}',
  );
  final termStart = marked.indexOf(_open);
  final termEnd = marked.indexOf(_close) - 1;
  final full = marked.replaceAll(_open, '').replaceAll(_close, '');
  if (full.trim().isEmpty) return '';

  var start = 0;
  for (var i = termStart - 1; i >= 0; i--) {
    if (_isSentenceEnd(full, i)) {
      start = i + 1;
      while (start < full.length && full[start] == ' ') {
        start++;
      }
      break;
    }
  }
  var end = full.length;
  for (var i = termEnd; i < full.length; i++) {
    if (_isSentenceEnd(full, i)) {
      end = i + 1;
      break;
    }
  }
  final sentence = full.substring(start, end).trimRight();
  return _capAroundTerm(
    sentence,
    (termStart - start).clamp(0, sentence.length),
    (termEnd - start).clamp(0, sentence.length),
    maxChars,
  );
}

class TermSource extends StatelessWidget {
  const TermSource({
    super.key,
    required this.highlight,
    required this.onJumpToHighlight,
  });

  final Highlight highlight;
  final VoidCallback onJumpToHighlight;

  @override
  Widget build(BuildContext context) {
    final c = context.paper;
    final l10n = AppLocalizations.of(context);
    final sentence = buildSourceSentence(highlight);
    final page = highlightPageNumber(highlight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (sentence.isNotEmpty) ...<Widget>[
          Container(
            padding: const EdgeInsets.only(left: PaperSpacing.tw2),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: PaperWeb.gray700, width: 2),
              ),
            ),
            child: Text(
              sentence,
              style: PaperTypography.explanationBody(
                c,
              ).copyWith(fontStyle: FontStyle.italic, color: PaperWeb.gray300),
            ),
          ),
          const SizedBox(height: PaperSpacing.tw2),
        ],
        PaperButton.quiet(
          key: const ValueKey<String>('glossary-go-to-source'),
          label: page == null
              ? l10n.glossaryGoToSourceNoPage
              : l10n.glossaryGoToSource(page),
          onPressed: onJumpToHighlight,
        ),
      ],
    );
  }
}
