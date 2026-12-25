import 'package:flutter_test/flutter_test.dart';
import 'package:paper/features/reader/text_layer_probe.dart';

void main() {
  test('probes the first three pages and a spread to the last', () {
    expect(textLayerProbePages(0), isEmpty);
    expect(textLayerProbePages(1), <int>[1]);
    expect(textLayerProbePages(3), <int>[1, 2, 3]);
    expect(textLayerProbePages(4), <int>[1, 2, 3, 4]);
    expect(textLayerProbePages(8), <int>[1, 2, 3, 4, 5, 6, 7, 8]);
    expect(textLayerProbePages(100), <int>[1, 2, 3, 23, 42, 62, 81, 100]);
  });
}
