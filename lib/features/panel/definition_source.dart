import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/paper_tokens.dart';
import '../../theme/theme_x.dart';
import 'term_source.dart';

final RegExp _subjectLead = RegExp(
  r'(?:^|, )(?:(?:the|an?|our|here|formally|in this (?:paper|work)),? )*'
  r'["“‘]?$',
  caseSensitive: false,
);
final RegExp _isA = RegExp(
  r'^ (?:is|are) (?:an?|the|any) '
  r'(?!(?:best|worst|most|least|same|only|first|last|main|reason|case|'
  r'(?:good|better|common|natural|popular|key|major|big|critical|crucial|'
  r'important) (?:choice|problem|challenge|part|step|factor|reason|issue))\b)',
  caseSensitive: false,
);
final RegExp _means = RegExp(
  r'^ (?:refers? to|denotes?|stands? for|means (?:an?|the)|'
  r'(?:is|are) defined (?:as|to be))\b',
  caseSensitive: false,
);
final RegExp _whichIs = RegExp(
  r'^,? ?(?:which (?:is|are)|i\.e\.,?|that is,) (?:an?|the) ',
  caseSensitive: false,
);
final RegExp _weDefine = RegExp(
  r'\bwe (?:\w+ )?define (?:the |an? )?["“‘]?$',
  caseSensitive: false,
);
final RegExp _as = RegExp(r'^ (?:as|to be)\b', caseSensitive: false);
final RegExp _weCall = RegExp(
  r'\bwe (?:call|term|dub|name) (?:\S+ ){0,8}["“‘]?$',
  caseSensitive: false,
);
final RegExp _calledLead = RegExp(
  r'\b(?:called|termed|dubbed|(?:known|referred to) as) (?:the |an? )?["“‘]?$',
  caseSensitive: false,
);
final RegExp _phraseEnd = RegExp(r'^ ?(?:[.,;:()]|$)');

/// "Convolutional Neural Networks (CNNs)": the words before the bracket
/// start with the letters of the short form.
bool _isShortForm(String before, String term, String after) {
  if (!before.endsWith('(') || !RegExp(r'^s?[),;]').hasMatch(after)) {
    return false;
  }
  final letters = term.replaceFirst(RegExp(r's$'), '');
  if (!RegExp(r'^[A-Z]{2,8}$').hasMatch(letters)) return false;
  final words = before
      .substring(0, before.length - 1)
      .split(RegExp(r'[\s-]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length < letters.length) return false;
  final initials = words
      .sublist(words.length - letters.length)
      .map((w) => w[0].toUpperCase())
      .join();
  return initials == letters;
}

bool _defines(String before, String term, String after) {
  if (_isShortForm(before, term, after)) return true;
  // Skip a closing quote and an abbreviation: "self-attention (SA) is a".
  final rest = after
      .replaceFirst(RegExp(r'^["”’]'), '')
      .replaceFirst(RegExp(r'^ \([^)]{1,40}\)'), '');
  return (_isA.hasMatch(rest) && _subjectLead.hasMatch(before)) ||
      _means.hasMatch(rest) ||
      _whichIs.hasMatch(rest) ||
      (_weDefine.hasMatch(before) && _as.hasMatch(rest)) ||
      ((_weCall.hasMatch(before) || _calledLead.hasMatch(before)) &&
          _phraseEnd.hasMatch(rest));
}

/// The sentence in the text around [term] that defines it, or null. Checks
/// the sentence with the term and the one after it. It prefers to miss a
/// definition over calling an ordinary sentence one.
String? findPaperDefinition({
  required String term,
  String contextBefore = '',
  String contextAfter = '',
}) {
  final here = SourceSentence.locate(contextBefore, term, contextAfter);
  if (here == null) return null;
  final next = here.next();
  for (final s in <SourceSentence?>[here, next]) {
    if (s == null) continue;
    final before = s.text.substring(s.start, s.termStart);
    final found = s.text.substring(s.termStart, s.termEnd);
    if (_defines(before, found, s.text.substring(s.termEnd, s.end))) {
      return s.quote(kTermSourceMaxChars);
    }
  }
  return null;
}

/// Says whether the paper itself defines the term or the text above is a
/// general explanation.
class DefinitionSourceNote extends StatelessWidget {
  const DefinitionSourceNote({
    super.key,
    required this.term,
    this.contextBefore = '',
    this.contextAfter = '',
    this.alreadyShown,
  });

  final String term;
  final String contextBefore;
  final String contextAfter;

  /// A sentence already on screen; the same quote is not repeated.
  final String? alreadyShown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = PaperTypography.explanationBody(context.paper)
        .copyWith(fontSize: 12, height: 16 / 12, color: PaperWeb.gray400);
    if (contextBefore.trim().isEmpty && contextAfter.trim().isEmpty) {
      return Text(l10n.definitionGeneralNoText, style: style);
    }
    final quote = findPaperDefinition(
      term: term,
      contextBefore: contextBefore,
      contextAfter: contextAfter,
    );
    if (quote == null) return Text(l10n.definitionGeneral, style: style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.definitionFromPaper,
          style: style.copyWith(
            fontWeight: FontWeight.w600,
            color: PaperWeb.gray300,
          ),
        ),
        if (quote != alreadyShown) ...<Widget>[
          const SizedBox(height: PaperSpacing.tw1),
          SourceQuote(quote),
        ],
      ],
    );
  }
}
