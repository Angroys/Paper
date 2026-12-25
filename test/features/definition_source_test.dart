import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper/features/panel/definition_source.dart';

import '../helpers.dart';

void main() {
  /// [text] with the term in square brackets.
  String? define(String text) {
    final a = text.indexOf('['), b = text.indexOf(']');
    return findPaperDefinition(
      term: text.substring(a + 1, b),
      contextBefore: text.substring(0, a),
      contextAfter: text.substring(b + 1),
    );
  }

  for (final text in <String>[
    'We build on it. [Self-attention] is an attention mechanism. It is fast.',
    'The [learning rate] is the step size of the update.',
    'In this paper, [tokens] are the units of text.',
    '[Self-attention] (SA) is a mechanism relating positions.',
    '[Perplexity] refers to the exponent of the loss.',
    'Here [d] denotes the model width.',
    'The [margin] is defined as the smallest distance.',
    'We define [recall] as the share of items found.',
    'We formally define the [regret] as a sum over rounds.',
    'We call this mechanism [scaled dot-product attention].',
    'This step is known as [annealing], after metallurgy.',
    'It uses [dropout], which is a way to regularise.',
    'We train Convolutional Neural Networks ([CNN]s) on images.',
    'We use Stochastic Gradient Descent ([SGD]) here.',
    'We use [dropout] in all layers. Dropout is a regularisation method.',
  ]) {
    test('finds a definition: $text', () => expect(define(text), isNotNull));
  }

  for (final text in <String>[
    '[Self-attention] is used in all layers.',
    'The [baseline] is shown in Table 2.',
    '[Our method] is better than the baseline.',
    '[Adam] is the best optimiser here.',
    '[Overfitting] is a common problem.',
    'The cost of [attention] is a function of length.',
    '[This] means that the loss falls.',
    'We call the function [softmax] to normalise.',
    'We evaluate on ImageNet ([IN]) and COCO.',
    'We use [dropout] in all layers. It is a method.',
  ]) {
    test('finds none: $text', () => expect(define(text), isNull));
  }

  test('quotes only the defining sentence, with split words joined', () {
    expect(
      define('Old text. [Self-attention] is an atten-\ntion mechanism. New.'),
      'Self-attention is an attention mechanism.',
    );
    final long = define('[Loss] is a ${'very long ' * 60}value.')!;
    expect(long.length, lessThanOrEqualTo(240));
    expect(long, endsWith('…'));
  });

  testWidgets('labels each source', (tester) async {
    Future<void> show(String before, String after) => tester.pumpWidget(
      testApp(
        Scaffold(
          body: DefinitionSourceNote(
            term: 'Loss',
            contextBefore: before,
            contextAfter: after,
          ),
        ),
      ),
    );
    await show('', ' is a number. Then more.');
    expect(find.text('Defined in the paper'), findsOneWidget);
    expect(find.text('Loss is a number.'), findsOneWidget);
    await show('We plot ', ' over time.');
    expect(
      find.text(
        'General explanation. No definition found in the text around this '
        'term.',
      ),
      findsOneWidget,
    );
    await show('', '');
    expect(
      find.text('General explanation. No text from the paper was checked.'),
      findsOneWidget,
    );
  });
}
