/// Pages to check for selectable text: the first three, then up to five more
/// spread evenly to the last page. A scanned cover or a few scanned front
/// pages no longer make the whole PDF count as scanned.
List<int> textLayerProbePages(int pageCount) {
  if (pageCount <= 0) return const <int>[];
  if (pageCount <= 3) {
    return <int>[for (var p = 1; p <= pageCount; p++) p];
  }
  return <int>{
    1,
    2,
    3,
    for (var i = 1; i <= 5; i++) 3 + ((pageCount - 3) * i / 5).ceil(),
  }.toList();
}
