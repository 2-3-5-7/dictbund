import "dart:convert";
import "dart:io";
import "dart:typed_data";

/// Indexed Simplemma surface forms. Keep only the compressed bytes, not
/// millions of Dart strings. See tool/build_lemmas.py for the file layout.
class LemmaLexicon {
  final ByteData data;
  late final Uint8List _bytes = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  late final int _count = data.getUint32(4, Endian.little);
  LemmaLexicon(this.data) {
    if (data.lengthInBytes < 12 ||
        data.getUint32(0) != 0x44424c31 ||
        _offset(_count) != data.lengthInBytes) {
      throw const FormatException("Invalid lemma dictionary");
    }
  }

  int _offset(int block) =>
      12 + 4 * _count + data.getUint32(8 + 4 * block, Endian.little);

  // Compare in the same UTF-8 byte order used by the dictionary builder.
  static int _compare(List<int> a, int offset, int length, List<int> b) {
    for (var i = 0; i < length && i < b.length; i++) {
      final delta = a[offset + i] - b[i];
      if (delta != 0) return delta;
    }
    return length - b.length;
  }

  String? exact(String word) {
    final query = utf8.encode(word);
    if (query.isEmpty || query.length > 255) return null;
    var lo = 0, hi = _count;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      final start = _offset(mid);
      if (_compare(_bytes, start + 1, _bytes[start], query) <= 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo == 0) return null;
    final start = _offset(lo - 1);
    final block = zlib.decode(
      Uint8List.sublistView(_bytes, start + 1 + _bytes[start], _offset(lo)),
    );
    final key = Uint8List(255);
    final lemma = Uint8List(255);
    var length = 0;
    var pos = 0;
    while (pos < block.length) {
      // Keys reuse a prefix of the preceding key. Lemmas either repeat
      // (255), or share a prefix with the current key.
      final shared = block[pos++];
      final tail = block[pos++];
      key.setRange(shared, shared + tail, block, pos);
      pos += tail;
      final cmp = _compare(key, 0, shared + tail, query);
      if (cmp > 0) return null;
      final prefix = block[pos++];
      if (prefix != 255) {
        final extra = block[pos++];
        length = prefix + extra;
        lemma.setRange(0, prefix, key);
        lemma.setRange(prefix, length, block, pos);
        pos += extra;
      }
      if (cmp == 0) return utf8.decode(lemma.sublist(0, length));
    }
    return null;
  }

  String? lookup(String word) {
    if (word.isEmpty || word.length > 255) return null;
    final lower = word.toLowerCase();
    final title = lower[0].toUpperCase() + lower.substring(1);
    for (final form in {
      word,
      lower,
      if (word == lower || word == word.toUpperCase()) title,
    }) {
      final hit = exact(form);
      if (hit != null) return hit;
    }
    return null;
  }
}
