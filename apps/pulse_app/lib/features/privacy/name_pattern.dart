/// A regular expression source that matches any of [names], the longest one
/// first, so "SHOP-PC-2" wins over "SHOP-PC".
///
/// Names that start alike share that part: `user(?:1|2(?:0)?)`. A plain
/// `user1|user2|user20` tries every name at every word, which takes minutes
/// for the event log of a server with thousands of accounts.
String anyNamePattern(Iterable<String> names) {
  final root = _Node();
  for (final name in names) {
    var node = root;
    for (final rune in name.runes) {
      node = node.next.putIfAbsent(rune, _Node.new);
    }
    node.isEnd = true;
  }
  return root.toPattern();
}

class _Node {
  final next = <int, _Node>{};
  bool isEnd = false;

  String toPattern() {
    if (next.isEmpty) return '';
    final branches = [
      for (final MapEntry(key: rune, value: node) in next.entries)
        '${_character(rune)}${node.toPattern()}',
    ];
    if (branches.length == 1 && !isEnd) return branches.single;
    return '(?:${branches.join('|')})${isEnd ? '?' : ''}';
  }

  /// `&` and `'` are allowed in names, and XML and HTML write them escaped.
  static String _character(int rune) => switch (String.fromCharCode(rune)) {
        '&' => '&(?:amp;)?',
        "'" => "(?:'|&apos;|&#39;)",
        final character => RegExp.escape(character),
      };
}
