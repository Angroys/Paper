import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../theme/theme_x.dart';
import '../../ui/ui.dart';
import '../reader/pdf_geometry.dart' show kHighlightContextLength;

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

/// The sentence around one occurrence of a term in the stored context.
class SourceSentence {
  const SourceSentence._(
    this.text,
    this.start,
    this.termStart,
    this.termEnd,
    this.end,
    this._cutStart,
  );

  final String text;
  final int start;
  final int termStart;
  final int termEnd;
  final int end;

  /// The stored context began in the middle of this sentence.
  final bool _cutStart;

  static SourceSentence? locate(String before, String term, String after) {
    final marked = _normalizeText('$before$_open$term$_close$after');
    final termStart = marked.indexOf(_open);
    final termEnd = marked.indexOf(_close) - 1;
    final text = marked.replaceAll(_open, '').replaceAll(_close, '');
    if (text.trim().isEmpty) return null;
    var start = 0;
    var cut = before.length >= kHighlightContextLength;
    for (var i = termStart - 1; i >= 0; i--) {
      if (_isSentenceEnd(text, i)) {
        start = _skipSpaces(text, i + 1);
        cut = false;
        break;
      }
    }
    if (cut) {
      // Drop the half word at the cut.
      final space = text.indexOf(' ');
      if (space != -1 && space < termStart) start = space + 1;
    }
    return SourceSentence._(
      text,
      start,
      termStart < start ? start : termStart,
      termEnd,
      _sentenceEnd(text, termEnd),
      cut,
    );
  }

  /// The following sentence, when it uses the same term.
  SourceSentence? next() {
    final from = _skipSpaces(text, end);
    if (from >= text.length || termEnd <= termStart) return null;
    final to = _sentenceEnd(text, from);
    final match = RegExp(
      '(?<![A-Za-z0-9])'
      '${RegExp.escape(text.substring(termStart, termEnd))}'
      '(?![A-Za-z0-9])',
      caseSensitive: false,
    ).firstMatch(text.substring(from, to));
    if (match == null) return null;
    return SourceSentence._(
      text,
      from,
      from + match.start,
      from + match.end,
      to,
      false,
    );
  }

  String quote(int maxChars) {
    final sentence = text.substring(start, end).trimRight();
    return _capAroundTerm(
      _cutStart ? '…$sentence' : sentence,
      (termStart - start).clamp(0, sentence.length),
      (termEnd - start).clamp(0, sentence.length),
      maxChars,
    );
  }
}

int _skipSpaces(String text, int from) {
  var i = from;
  while (i < text.length && text[i] == ' ') {
    i++;
  }
  return i;
}

int _sentenceEnd(String text, int from) {
  for (var i = from; i < text.length; i++) {
    if (_isSentenceEnd(text, i)) return i + 1;
  }
  return text.length;
}

String buildSourceSentence(
  Highlight highlight, {
  int maxChars = kTermSourceMaxChars,
}) =>
    SourceSentence.locate(
      highlight.contextBefore ?? '',
      highlight.selectedText,
      highlight.contextAfter ?? '',
    )?.quote(maxChars) ??
    '';

/// A sentence from the paper, set off by a rule on its left.
class SourceQuote extends StatelessWidget {
  const SourceQuote(this.sentence, {super.key});

  final String sentence;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(left: PaperSpacing.tw2),
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: PaperWeb.gray700, width: 2)),
    ),
    child: Text(
      sentence,
      style: PaperTypography.explanationBody(context.paper)
          .copyWith(fontStyle: FontStyle.italic, color: PaperWeb.gray300),
    ),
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
    final l10n = AppLocalizations.of(context);
    final sentence = buildSourceSentence(highlight);
    final page = highlightPageNumber(highlight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (sentence.isNotEmpty) ...<Widget>[
          SourceQuote(sentence),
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
