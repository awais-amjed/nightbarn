import '../../../data/classes/search_hit.dart';
import '../message_markup.dart';

/// A result's spoilers, covered as everywhere a message is not pressed open.
///
/// The words stay searchable: whoever types them already knows them, and a
/// result only says that they are in a spoiler.
class SearchSpoilers {
  const SearchSpoilers._();

  static final RegExp _marks = RegExp(
    '[${SearchHit.markStart}${SearchHit.markEnd}]',
  );

  /// [marked], a text with its matches marked, with every spoiler in it
  /// covered. A match that touches one marks the cover instead. One text at a
  /// time (`SearchDoc.textEnd`): run together, one can open what another hides.
  static String cover(String marked) {
    final plain = marked.replaceAll(_marks, '');
    if (!plain.contains('||')) return marked;
    final spoilers = [
      for (final r in markupRegions(plain))
        if (r.marker == Marker.spoiler) r,
    ];
    if (spoilers.isEmpty) return marked;

    final out = StringBuffer();
    var next = 0;
    // Whether a match is open, and where the text is without the marks.
    var open = false;
    var at = 0;
    var i = 0;
    while (i < marked.length) {
      final isMark = _marks.hasMatch(marked[i]);
      if (!isMark && next < spoilers.length && at == spoilers[next].start) {
        final end = spoilers[next++].end;
        var openAfter = open;
        var touched = open;
        while (at < end) {
          if (_marks.hasMatch(marked[i])) {
            openAfter = marked[i] == SearchHit.markStart;
            touched = true;
          } else {
            at++;
          }
          i++;
        }
        if (touched && !open) out.write(SearchHit.markStart);
        out.write(coveredSpoiler);
        if (touched && !openAfter) out.write(SearchHit.markEnd);
        open = openAfter;
        continue;
      }
      if (isMark) {
        open = marked[i] == SearchHit.markStart;
      } else {
        at++;
      }
      out.write(marked[i]);
      i++;
    }
    return out.toString();
  }
}
