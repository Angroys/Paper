import '../../domain/domain.dart';
import 'term_source.dart';

String buildGlossaryMarkdown({
  required String paperTitle,
  required List<GlossaryTerm> terms,
  Map<String, Highlight> highlights = const <String, Highlight>{},
}) {
  final title = paperTitle.trim();
  final blocks = <String>[];
  if (title.isNotEmpty) blocks.add('# $title');
  for (final term in terms) {
    final lines = <String>['## ${term.term.trim()}'];
    final explanation = term.explanation.trim();
    if (explanation.isNotEmpty) lines.add(explanation);
    final highlight = term.highlightId == null
        ? null
        : highlights[term.highlightId];
    final sentence = highlight == null ? '' : buildSourceSentence(highlight);
    if (sentence.isNotEmpty) {
      lines.add('');
      lines.add('> $sentence');
    }
    final page = highlight == null ? null : highlightPageNumber(highlight);
    if (title.isNotEmpty && page != null) {
      lines.add('');
      lines.add('Source: $title, page $page');
    }
    blocks.add(lines.join('\n'));
  }
  return blocks.join('\n\n');
}
