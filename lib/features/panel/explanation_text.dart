import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../theme/theme_x.dart';
import '../../ui/ui.dart';

class ExplanationParts {
  const ExplanationParts({
    required this.plain,
    required this.formal,
    required this.short,
  });

  final String plain;
  final String formal;
  final String short;

  bool get hasMore => formal.isNotEmpty || short != plain;
}

const Set<String> _abbreviations = <String>{
  'e.g',
  'i.e',
  'al',
  'fig',
  'figs',
  'eq',
  'eqs',
  'no',
  'nos',
  'vs',
  'cf',
  'etc',
  'dr',
  'mr',
  'mrs',
  'ms',
  'prof',
  'approx',
  'sec',
  'secs',
  'ref',
  'refs',
  'vol',
  'vols',
  'pp',
};

ExplanationParts splitExplanationText(String text) {
  final paragraphs = text
      .trim()
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (paragraphs.isEmpty) {
    return const ExplanationParts(plain: '', formal: '', short: '');
  }
  final String plain;
  final String formal;
  if (paragraphs.length == 1) {
    plain = paragraphs.first;
    formal = '';
  } else {
    formal = paragraphs.first;
    plain = paragraphs.sublist(1).join('\n\n');
  }
  return ExplanationParts(
    plain: plain,
    formal: formal,
    short: _firstSentence(plain),
  );
}

ExplanationParts splitExplanation(String text) => splitExplanationText(text);

String _firstSentence(String paragraph) {
  final text = paragraph.trim();
  if (text.isEmpty) return '';
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch != '.' && ch != '!' && ch != '?') continue;
    if (ch == '.') {
      if (_isDecimalPoint(text, i)) continue;
      if (_isAbbreviation(text, i)) continue;
    }
    var end = i + 1;
    while (end < text.length && _isClosingPunctuation(text[end])) {
      end++;
    }
    if (end >= text.length) return text;
    if (!_isWhitespace(text[end])) continue;
    var next = end;
    while (next < text.length && _isWhitespace(text[next])) {
      next++;
    }
    if (next >= text.length) return text;
    return text.substring(0, end).trim();
  }
  return text;
}

bool _isWhitespace(String ch) => ch.trim().isEmpty;

bool _isClosingPunctuation(String ch) =>
    ch == '"' || ch == "'" || ch == ')' || ch == ']' || ch == '”' || ch == '’';

bool _isDecimalPoint(String text, int i) {
  if (i == 0 || i + 1 >= text.length) return false;
  final before = text.codeUnitAt(i - 1);
  final after = text.codeUnitAt(i + 1);
  return before >= 0x30 && before <= 0x39 && after >= 0x30 && after <= 0x39;
}

bool _isAbbreviation(String text, int i) {
  var start = i;
  while (start > 0) {
    final ch = text[start - 1];
    if (_isLetter(ch) || ch == '.') {
      start--;
    } else {
      break;
    }
  }
  var token = text.substring(start, i).toLowerCase();
  while (token.endsWith('.')) {
    token = token.substring(0, token.length - 1);
  }
  return token.isNotEmpty && _abbreviations.contains(token);
}

bool _isLetter(String ch) {
  final code = ch.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);
}

class ExplanationText extends StatefulWidget {
  const ExplanationText({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<ExplanationText> createState() => _ExplanationTextState();
}

class _ExplanationTextState extends State<ExplanationText> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant ExplanationText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final parts = splitExplanationText(widget.text);
    if (parts.plain.isEmpty && parts.formal.isEmpty) {
      return const SizedBox.shrink();
    }
    if (!parts.hasMore) {
      return Text(parts.short, style: widget.style);
    }
    final eyebrow = PaperTypography.eyebrow(context.paper);
    final Widget body;
    if (!_expanded) {
      body = Text(parts.short, style: widget.style);
    } else if (parts.formal.isEmpty) {
      body = Text(parts.plain, style: widget.style);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.explanationAnalogyHeading.toUpperCase(), style: eyebrow),
          const SizedBox(height: PaperSpacing.tw1),
          Text(parts.plain, style: widget.style),
          const SizedBox(height: PaperSpacing.tw3),
          Text(l10n.explanationFormalHeading.toUpperCase(), style: eyebrow),
          const SizedBox(height: PaperSpacing.tw1),
          Text(parts.formal, style: widget.style),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        body,
        const SizedBox(height: PaperSpacing.tw1),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PaperButton.quiet(
            label: _expanded
                ? l10n.explanationShowLess
                : l10n.explanationShowMore,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ),
      ],
    );
  }
}
