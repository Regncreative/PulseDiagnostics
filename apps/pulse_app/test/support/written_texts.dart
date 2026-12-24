/// A text written into Dart code, and where.
class WrittenText {
  const WrittenText(this.text, this.line);

  /// What the literal says; inserted values are [insertedValue].
  final String text;
  final int line;

  static const insertedValue = '…';

  @override
  String toString() => '$line: “$text”';
}

/// Finds the string literals in Dart code that read like texts for people.
///
/// It reads literals, comments and brackets, not the whole language, so it
/// goes by how a literal looks and what it is handed to. Left out are
///
/// * names, keys and paths: one word that does not start with a capital
///   letter, or anything without a word,
/// * what is handed to [_notShown], such as a log or an exception for
///   developers,
/// * what is only compared,
/// * lines that end in `// Not translated: why`, and the statement or element
///   below a line with only that comment.
List<WrittenText> writtenTexts(String code) => _Reader(code).read();

/// The end of a name: what is handed to it is not shown to people.
final _notShown = RegExp(
  r'(?:[lL]ogger\??\.\w+|<AppLogger>\(\)\.\w+|\b_?log|\b_?(?:warn|debug)|debugPrint|Key|RegExp'
  r'|\w*Error(?:\.\w+)?|FormatException|assert|Deprecated|MethodChannel|DynamicLibrary\.\w+'
  r'|\.(?:contains|startsWith|endsWith|indexOf|split|replaceAll|replaceFirst'
  r'|allMatches|hasMatch|lookupFunction|join|getString|setString|remove))$',
);

/// Code before a literal that is compared, looked up or only for developers.
final _notText = RegExp(
  r'(?:==|!=|\bcase|\|\||[\w)\]!?]\[|\bimport|\bexport|\bpart'
  r'|toString\(\) =>)$',
);

final _exempt = RegExp(r'^//\s*Not translated: \S');

class _Bracket {
  _Bracket(this.notShown, {required this.exempt});

  final bool notShown;

  /// Whether a comment above exempts what stands in this bracket now.
  bool exempt;
}

class _Reader {
  _Reader(this.code);

  final String code;
  final _found = <WrittenText>[];
  final _open = [_Bracket(false, exempt: false)];
  int _at = 0;

  /// Literals side by side are one text.
  StringBuffer? _text;
  int _textAt = 0;
  bool _compared = false;

  List<WrittenText> read() {
    while (_at < code.length) {
      _step();
    }
    _endText();
    final exemptLines = <int>{
      for (final (i, line) in code.split('\n').indexed)
        if (line.contains(RegExp(r'\S.*//\s*Not translated: \S'))) i + 1,
    };
    return [
      for (final text in _found)
        if (!exemptLines.contains(text.line)) text,
    ];
  }

  void _step() {
    final rest = code.substring(_at, (_at + 3).clamp(0, code.length));
    if (rest.startsWith('//')) {
      final end = _find('\n');
      final alone = code
          .substring(code.lastIndexOf('\n', _at) + 1, _at)
          .trim()
          .isEmpty;
      if (alone && _exempt.hasMatch(code.substring(_at, end))) {
        _endText();
        _open.last.exempt = true;
      }
      _at = end;
      return;
    }
    if (rest.startsWith('/*')) {
      _at = _find('*/') + 2;
      return;
    }
    final char = rest[0];
    if (char == "'" || char == '"') return _literal(raw: false);
    if (char == 'r' &&
        rest.length > 1 &&
        (rest[1] == "'" || rest[1] == '"') &&
        !_isWord(_at - 1)) {
      _at++;
      return _literal(raw: true);
    }
    if (char.trim().isEmpty) {
      _at++;
      return;
    }
    _endText();
    switch (char) {
      case '(' || '[' || '{':
        final before = code
            .substring((_at - 60).clamp(0, _at), _at)
            .trimRight();
        _open.add(
          _Bracket(
            _open.last.notShown || (char == '(' && _notShown.hasMatch(before)),
            exempt: _open.last.exempt,
          ),
        );
      case ')' || ']' || '}':
        if (_open.length > 1) _open.removeLast();
        if (char == '}') _endElement();
      case ',' || ';':
        _endElement();
    }
    _at++;
  }

  /// A comment exempts one statement or element, with all that is in it.
  void _endElement() =>
      _open.last.exempt = _open.length > 1 && _open[_open.length - 2].exempt;

  void _literal({required bool raw}) {
    if (_text == null) {
      _text = StringBuffer();
      _textAt = _at;
      final before = code.substring((_at - 30).clamp(0, _at), _at).trimRight();
      _compared = _notText.hasMatch(before);
    }
    final quote = code[_at];
    final triple = code.startsWith(quote * 3, _at);
    final end = triple ? quote * 3 : quote;
    _at += end.length;
    while (_at < code.length && !code.startsWith(end, _at)) {
      if (!raw && code[_at] == r'\') {
        _text!.write(code[_at + 1] == 'n' ? '\n' : code[_at + 1]);
        _at += 2;
      } else if (!raw && code[_at] == r'$') {
        _text!.write(WrittenText.insertedValue);
        _inserted();
      } else {
        _text!.write(code[_at]);
        _at++;
      }
    }
    _at += end.length;
  }

  /// Skips `$name` or `${…}`; texts inside the braces count on their own.
  void _inserted() {
    _at++;
    if (code[_at] != '{') {
      while (_isWord(_at)) {
        _at++;
      }
      return;
    }
    final (text, textAt, compared) = (_text, _textAt, _compared);
    final exempt = _open.last.exempt;
    _text = null;
    final depth = _open.length;
    _step();
    while (_open.length > depth) {
      _step();
    }
    _open.last.exempt = exempt;
    _text = text;
    _textAt = textAt;
    _compared = compared;
  }

  void _endText() {
    final text = _text?.toString();
    _text = null;
    if (text == null || _compared) return;
    // A name in a map, a JSON object or a switch.
    final isKey =
        RegExp(r'^\s*(?::|=>)').hasMatch(code.substring(_at)) &&
        !text.contains(' ');
    if (isKey || _open.last.notShown || _open.last.exempt) return;
    if (!_readsLikeText(text)) return;
    final line = '\n'.allMatches(code.substring(0, _textAt)).length + 1;
    _found.add(WrittenText(text, line));
  }

  static bool _readsLikeText(String text) {
    if (!RegExp('[A-Za-z]{2}').hasMatch(text)) return false;
    // A path or a key of the registry.
    if (RegExp(r'^\S*[/\\][\w.]').hasMatch(text)) return false;
    return RegExp(r'^[A-Z][a-z]+\b').hasMatch(text) ||
        RegExp(r'[A-Za-z]{2}\S*\s|\s\S*[A-Za-z]{2}').hasMatch(text);
  }

  int _find(String text) {
    final at = code.indexOf(text, _at);
    return at < 0 ? code.length : at;
  }

  bool _isWord(int at) =>
      at >= 0 && at < code.length && RegExp(r'\w').hasMatch(code[at]);
}
