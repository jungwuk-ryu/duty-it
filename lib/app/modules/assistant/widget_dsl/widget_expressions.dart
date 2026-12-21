/// The assistant's widget expressions: small formulas that turn a widget's
/// state and computed values into text, visibility and action values.
///
/// This is a port of the server's `WidgetExpressions`, which is the reference
/// for both syntax and meaning. Both run the same conformance cases
/// (`test/fixtures/assistant/expression-cases.json`), so a widget computes the
/// same numbers in the app as on the server.
library;

/// A syntax error, or a computation that went past a limit. [position] is
/// where in the source the problem is, from 0, or -1 when unknown.
class ExpressionException implements Exception {
  ExpressionException(this.message, [this.position = -1]);

  final String message;
  final int position;

  @override
  String toString() => 'ExpressionException($position): $message';
}

/// A parsed expression.
sealed class WidgetExpr {
  const WidgetExpr(this.position);

  final int position;
}

final class LiteralExpr extends WidgetExpr {
  const LiteralExpr(this.value, super.position);

  final Object? value;
}

final class ListExpr extends WidgetExpr {
  const ListExpr(this.items, super.position);

  final List<WidgetExpr> items;
}

final class IdentifierExpr extends WidgetExpr {
  const IdentifierExpr(this.name, super.position);

  final String name;
}

final class MemberExpr extends WidgetExpr {
  const MemberExpr(this.target, this.name, super.position);

  final WidgetExpr target;
  final String name;
}

final class IndexExpr extends WidgetExpr {
  const IndexExpr(this.target, this.index, super.position);

  final WidgetExpr target;
  final WidgetExpr index;
}

final class CallExpr extends WidgetExpr {
  const CallExpr(this.function, this.args, super.position);

  final String function;
  final List<WidgetExpr> args;
}

final class UnaryExpr extends WidgetExpr {
  const UnaryExpr(this.operator, this.operand, super.position);

  final String operator;
  final WidgetExpr operand;
}

final class BinaryExpr extends WidgetExpr {
  const BinaryExpr(this.operator, this.left, this.right, super.position);

  final String operator;
  final WidgetExpr left;
  final WidgetExpr right;
}

final class ConditionalExpr extends WidgetExpr {
  const ConditionalExpr(
    this.condition,
    this.whenTrue,
    this.whenFalse,
    super.position,
  );

  final WidgetExpr condition;
  final WidgetExpr whenTrue;
  final WidgetExpr whenFalse;
}

/// A piece of a `"점수 {{score}}점"` template.
sealed class TemplatePart {
  const TemplatePart();
}

final class TemplateText extends TemplatePart {
  const TemplateText(this.text);

  final String text;
}

final class TemplateExpression extends TemplatePart {
  const TemplateExpression(this.source, this.expr);

  final String source;
  final WidgetExpr expr;
}

/// A calendar day, as the server's `LocalDate`.
class ExpressionDate implements Comparable<ExpressionDate> {
  const ExpressionDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  /// Today in Seoul, where the service runs.
  factory ExpressionDate.today([DateTime? now]) {
    final seoul = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));
    return ExpressionDate(seoul.year, seoul.month, seoul.day);
  }

  /// Parses `YYYY-MM-DD` strictly, as `LocalDate.parse` does.
  static ExpressionDate? tryParse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1) return null;
    if (day > DateTime.utc(year, month + 1, 0).day) return null;
    return ExpressionDate(year, month, day);
  }

  int get _epochDay =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ 86400000;

  int daysUntil(ExpressionDate other) => other._epochDay - _epochDay;

  @override
  int compareTo(ExpressionDate other) => _epochDay.compareTo(other._epochDay);

  @override
  bool operator ==(Object other) =>
      other is ExpressionDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}'
      '-${day.toString().padLeft(2, '0')}';
}

abstract final class WidgetExpressions {
  static const maxSourceLength = 300;
  static const maxNesting = 32;
  static const maxSteps = 10000;
  static const maxStringLength = 10000;
  static const _maxDecimals = 10;

  /// Function name → how many arguments it takes, `null` meaning no limit.
  static const functions = <String, (int, int?)>{
    'round': (1, 2),
    'floor': (1, 1),
    'ceil': (1, 1),
    'abs': (1, 1),
    'min': (1, null),
    'max': (1, null),
    'clamp': (3, 3),
    'sum': (1, 1),
    'avg': (1, 1),
    'len': (1, 1),
    'str': (1, 1),
    'num': (1, 1),
    'fixed': (1, 2),
    'format': (1, 1),
    'pct': (1, 2),
    'includes': (2, 2),
    'join': (1, 2),
    'if': (3, 3),
    'daysUntil': (1, 1),
    'today': (0, 0),
  };

  static WidgetExpr parse(String source) {
    if (_isBlank(source)) throw ExpressionException('식이 비어 있어요', 0);
    if (source.length > maxSourceLength) {
      throw ExpressionException(
        '식이 너무 길어요 (${source.length}자, 최대 $maxSourceLength자)',
        0,
      );
    }
    return _Parser(_Tokenizer(source).tokenize()).parseAll();
  }

  /// The state and computed names [expr] reads, without member and function
  /// names.
  static Set<String> identifiers(WidgetExpr expr) {
    final out = <String>{};
    void collect(WidgetExpr e) {
      switch (e) {
        case LiteralExpr():
          break;
        case IdentifierExpr(:final name):
          out.add(name);
        case ListExpr(:final items):
          items.forEach(collect);
        case MemberExpr(:final target):
          collect(target);
        case IndexExpr(:final target, :final index):
          collect(target);
          collect(index);
        case CallExpr(:final args):
          args.forEach(collect);
        case UnaryExpr(:final operand):
          collect(operand);
        case BinaryExpr(:final left, :final right):
          collect(left);
          collect(right);
        case ConditionalExpr(
          :final condition,
          :final whenTrue,
          :final whenFalse,
        ):
          collect(condition);
          collect(whenTrue);
          collect(whenFalse);
      }
    }

    collect(expr);
    return out;
  }

  /// The canonical form the server sends: `==` for `===`, strings in single
  /// quotes, and only the parentheses that are needed.
  static String format(WidgetExpr expr) => _Printer.print(expr, 0);

  /// Splits `"점수 {{score}}점"` into text and expressions. An unclosed `{{`,
  /// an empty `{{ }}` or a syntax error throws.
  static List<TemplatePart> parseTemplate(String template) {
    final parts = <TemplatePart>[];
    var index = 0;
    while (index < template.length) {
      final open = template.indexOf('{{', index);
      if (open < 0) {
        parts.add(TemplateText(template.substring(index)));
        break;
      }
      if (open > index) {
        parts.add(TemplateText(template.substring(index, open)));
      }
      final close = template.indexOf('}}', open + 2);
      if (close < 0) {
        throw ExpressionException("'{{' 를 닫는 '}}' 가 없어요", open);
      }
      final source = _trim(template.substring(open + 2, close));
      if (source.contains('{{')) {
        throw ExpressionException("'{{' 안에 다시 '{{' 를 쓸 수 없어요", open);
      }
      if (source.isEmpty) throw ExpressionException("빈 '{{ }}' 가 있어요", open);
      final WidgetExpr expr;
      try {
        expr = parse(source);
      } on ExpressionException catch (e) {
        throw ExpressionException('{{$source}} — ${e.message}', open);
      }
      parts.add(TemplateExpression(source, expr));
      index = close + 2;
    }
    return parts;
  }

  static bool hasExpressions(String template) => template.contains('{{');

  static String formatTemplate(List<TemplatePart> parts) => parts
      .map(
        (part) => switch (part) {
          TemplateText(:final text) => text,
          TemplateExpression(:final expr) => '{{${format(expr)}}}',
        },
      )
      .join();

  /// Fills a template in. A template that does not parse is shown as it is,
  /// and an expression that fails to compute becomes empty text.
  static String interpolate(
    String template,
    Map<String, Object?> env, {
    ExpressionDate? today,
  }) {
    final List<TemplatePart> parts;
    try {
      parts = parseTemplate(template);
    } on ExpressionException {
      return template;
    }
    return interpolateParts(parts, env, today: today);
  }

  static String interpolateParts(
    List<TemplatePart> parts,
    Map<String, Object?> env, {
    ExpressionDate? today,
  }) {
    final buffer = StringBuffer();
    for (final part in parts) {
      switch (part) {
        case TemplateText(:final text):
          buffer.write(text);
        case TemplateExpression(:final expr):
          try {
            buffer.write(stringify(evaluate(expr, env, today: today)));
          } on ExpressionException {
            // A failed expression shows nothing, as on the server.
          }
      }
    }
    return buffer.toString();
  }

  static Object? evaluate(
    WidgetExpr expr,
    Map<String, Object?> env, {
    ExpressionDate? today,
  }) => _Evaluator(env, today ?? ExpressionDate.today()).eval(expr);

  /// Text for the screen: null as empty, whole numbers without a decimal
  /// point, lists joined with ", ".
  static String stringify(Object? value) => switch (value) {
    null => '',
    String() => value,
    bool() => value.toString(),
    num() => formatNumber(value.toDouble()),
    List() => value.map(stringify).join(', '),
    Map() =>
      '{${value.entries.map((e) => '${e.key}: ${stringify(e.value)}').join(', ')}}',
    _ => value.toString(),
  };

  static bool truthy(Object? value) => switch (value) {
    null => false,
    bool() => value,
    num() => value.toDouble() != 0 && !value.toDouble().isNaN,
    String() => value.isNotEmpty,
    List() => value.isNotEmpty,
    _ => true,
  };

  /// A JSON value as an expression value: every number a double.
  static Object? normalize(Object? value) => switch (value) {
    null || String() || bool() => value,
    num() => value.toDouble().isFinite ? value.toDouble() : null,
    List() => value.map(normalize).toList(),
    Map() => {
      for (final entry in value.entries)
        entry.key.toString(): normalize(entry.value),
    },
    _ => value.toString(),
  };

  static String formatNumber(double value) {
    if (!value.isFinite) return '';
    if (value == value.roundToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    return _Decimal.fromDouble(value).stripTrailingZeros().toPlainString();
  }

  static bool valueEquals(Object? a, Object? b) {
    final left = normalize(a);
    final right = normalize(b);
    if (left == null || right == null) return left == null && right == null;
    if (left is double && right is double) return left == right;
    if (left is List && right is List) {
      if (left.length != right.length) return false;
      for (var i = 0; i < left.length; i++) {
        if (!valueEquals(left[i], right[i])) return false;
      }
      return true;
    }
    if (left is Map && right is Map) {
      if (left.length != right.length) return false;
      for (final key in left.keys) {
        if (!right.containsKey(key)) return false;
        if (!valueEquals(left[key], right[key])) return false;
      }
      return true;
    }
    return left == right;
  }

  static final _whitespace = RegExp(
    r'[\p{Zs}\p{Zl}\p{Zp}\t\n\x0B\f\r\x1C-\x1F]',
    unicode: true,
  );
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _letterOrDigit = RegExp(r'[\p{L}\p{Nd}]', unicode: true);

  static bool _isWhitespaceUnit(int unit) {
    if (unit == 0x20 || (unit >= 0x09 && unit <= 0x0D)) return true;
    if (unit < 0x80) return unit >= 0x1C && unit <= 0x1F;
    return _whitespace.hasMatch(String.fromCharCode(unit));
  }

  static bool _isLetterUnit(int unit) {
    if (unit < 0x80) {
      return (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
    }
    return _letter.hasMatch(String.fromCharCode(unit));
  }

  static bool _isLetterOrDigitUnit(int unit) {
    if (unit < 0x80) {
      return (unit >= 0x30 && unit <= 0x39) || _isLetterUnit(unit);
    }
    return _letterOrDigit.hasMatch(String.fromCharCode(unit));
  }

  static bool _isBlank(String text) {
    for (var i = 0; i < text.length; i++) {
      if (!_isWhitespaceUnit(text.codeUnitAt(i))) return false;
    }
    return true;
  }

  /// Kotlin's `trim()`: whitespace by its own definition.
  static String _trim(String text) {
    var start = 0;
    var end = text.length;
    while (start < end && _isWhitespaceUnit(text.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _isWhitespaceUnit(text.codeUnitAt(end - 1))) {
      end--;
    }
    return text.substring(start, end);
  }
}

enum _TokenType { number, string, ident, op, end }

class _Token {
  const _Token(this.type, this.text, this.position, [this.value]);

  final _TokenType type;
  final String text;
  final int position;
  final Object? value;
}

class _Tokenizer {
  _Tokenizer(this.source);

  final String source;
  var _index = 0;

  /// Longest symbols first.
  static const _symbols = [
    '===', '!==', '==', '!=', '<=', '>=', '&&', '||', //
    '?', ':', '<', '>', '+', '-', '*', '/', '%', '!', '.', '[', ']', '(', ')',
    ',',
  ];

  List<_Token> tokenize() {
    final tokens = <_Token>[];
    while (true) {
      while (_index < source.length &&
          WidgetExpressions._isWhitespaceUnit(source.codeUnitAt(_index))) {
        _index++;
      }
      if (_index >= source.length) {
        tokens.add(_Token(_TokenType.end, '', _index));
        return tokens;
      }
      final unit = source.codeUnitAt(_index);
      if (_isAsciiDigit(unit)) {
        tokens.add(_number());
      } else if (unit == 0x27 || unit == 0x22) {
        tokens.add(_string(unit));
      } else if (WidgetExpressions._isLetterUnit(unit) || unit == 0x5F) {
        tokens.add(_identifier());
      } else {
        tokens.add(_operator());
      }
    }
  }

  static bool _isAsciiDigit(int unit) => unit >= 0x30 && unit <= 0x39;

  _Token _number() {
    final start = _index;
    while (_index < source.length && _isAsciiDigit(source.codeUnitAt(_index))) {
      _index++;
    }
    if (_index + 1 < source.length &&
        source.codeUnitAt(_index) == 0x2E &&
        _isAsciiDigit(source.codeUnitAt(_index + 1))) {
      _index++;
      while (_index < source.length &&
          _isAsciiDigit(source.codeUnitAt(_index))) {
        _index++;
      }
    }
    if (_index < source.length) {
      final unit = source.codeUnitAt(_index);
      if (WidgetExpressions._isLetterOrDigitUnit(unit) || unit == 0x5F) {
        throw ExpressionException(
          "숫자 뒤에 글자가 붙어 있어요: '${source.substring(start, _index + 1)}'",
          start,
        );
      }
    }
    final text = source.substring(start, _index);
    return _Token(_TokenType.number, text, start, double.parse(text));
  }

  _Token _string(int quote) {
    final start = _index++;
    final quoteChar = String.fromCharCode(quote);
    final builder = StringBuffer();
    while (true) {
      if (_index >= source.length) {
        throw ExpressionException('따옴표($quoteChar)가 닫히지 않았어요', start);
      }
      final unit = source.codeUnitAt(_index);
      if (unit == quote) {
        _index++;
        return _Token(
          _TokenType.string,
          source.substring(start, _index),
          start,
          builder.toString(),
        );
      }
      if (unit == 0x5C) {
        if (_index + 1 >= source.length) {
          throw ExpressionException('따옴표($quoteChar)가 닫히지 않았어요', start);
        }
        final escaped = source[_index + 1];
        builder.write(switch (escaped) {
          'n' => '\n',
          't' => '\t',
          '\\' || "'" || '"' => escaped,
          _ => throw ExpressionException("쓸 수 없는 이스케이프 '\\$escaped'", _index),
        });
        _index += 2;
      } else {
        builder.writeCharCode(unit);
        _index++;
      }
    }
  }

  _Token _identifier() {
    final start = _index;
    while (_index < source.length) {
      final unit = source.codeUnitAt(_index);
      if (!WidgetExpressions._isLetterOrDigitUnit(unit) && unit != 0x5F) break;
      _index++;
    }
    return _Token(_TokenType.ident, source.substring(start, _index), start);
  }

  _Token _operator() {
    final start = _index;
    final symbol = _symbols.firstWhere(
      (s) => source.startsWith(s, _index),
      orElse: () =>
          throw ExpressionException(_unexpected(source[_index]), start),
    );
    _index += symbol.length;
    final canonical = switch (symbol) {
      '===' => '==',
      '!==' => '!=',
      _ => symbol,
    };
    return _Token(_TokenType.op, canonical, start);
  }

  static String _unexpected(String c) => switch (c) {
    '=' => "'=' 대신 비교는 '==' 를 쓰세요 (값 바꾸기는 set 동작으로)",
    '&' => "'&' 대신 '&&' 를 쓰세요",
    '|' => "'|' 대신 '||' 를 쓰세요",
    '{' || '}' => "식 안에 '{' '}' 를 쓸 수 없어요",
    '`' => "백틱(`) 글자는 쓸 수 없어요 — 'a' + b 처럼 이으세요",
    _ => "쓸 수 없는 문자 '$c'",
  };
}

class _Parser {
  _Parser(this.tokens);

  final List<_Token> tokens;
  var _index = 0;
  var _depth = 0;

  static const _or = {'||'};
  static const _and = {'&&'};
  static const _equality = {'==', '!='};
  static const _comparison = {'<', '<=', '>', '>='};
  static const _additive = {'+', '-'};
  static const _multiplicative = {'*', '/', '%'};

  WidgetExpr parseAll() {
    final expr = _conditional();
    final token = _peek();
    if (token.type != _TokenType.end) {
      throw ExpressionException(
        "'${token.text}' 앞에서 식이 끝나야 해요 (연산자가 빠졌나요?)",
        token.position,
      );
    }
    return expr;
  }

  _Token _peek() => tokens[_index];

  _Token _next() => tokens[_index++];

  bool _isOp(String symbol) {
    final token = _peek();
    return token.type == _TokenType.op && token.text == symbol;
  }

  bool _accept(String symbol) {
    if (!_isOp(symbol)) return false;
    _index++;
    return true;
  }

  void _expect(String symbol, String context) {
    if (_accept(symbol)) return;
    final token = _peek();
    final found = token.type == _TokenType.end ? '식의 끝' : "'${token.text}'";
    throw ExpressionException(
      "$context: '$symbol' 가 와야 하는데 $found 가 있어요",
      token.position,
    );
  }

  T _nested<T>(T Function() block) {
    if (++_depth > WidgetExpressions.maxNesting) {
      throw ExpressionException(
        '식이 너무 깊게 중첩됐어요 (최대 ${WidgetExpressions.maxNesting}단계)',
        _peek().position,
      );
    }
    try {
      return block();
    } finally {
      _depth--;
    }
  }

  WidgetExpr _conditional() => _nested(() {
    final condition = _binary(_or, () => _binary(_and, _equalityLevel));
    if (_accept('?')) {
      final whenTrue = _conditional();
      _expect(':', '조건식 a ? b : c');
      return ConditionalExpr(
        condition,
        whenTrue,
        _conditional(),
        condition.position,
      );
    }
    return condition;
  });

  WidgetExpr _equalityLevel() => _binary(
    _equality,
    () => _binary(
      _comparison,
      () => _binary(_additive, () => _binary(_multiplicative, _unary)),
    ),
  );

  WidgetExpr _binary(Set<String> operators, WidgetExpr Function() operand) {
    var left = operand();
    while (_peek().type == _TokenType.op && operators.contains(_peek().text)) {
      final operator = _next();
      left = BinaryExpr(operator.text, left, operand(), operator.position);
    }
    return left;
  }

  WidgetExpr _unary() {
    final token = _peek();
    if (token.type == _TokenType.op &&
        (token.text == '!' || token.text == '-')) {
      _next();
      return _nested(() => UnaryExpr(token.text, _unary(), token.position));
    }
    return _postfix();
  }

  WidgetExpr _postfix() {
    var expr = _primary();
    while (true) {
      if (_accept('.')) {
        final name = _next();
        if (name.type != _TokenType.ident) {
          throw ExpressionException("'.' 뒤에는 이름이 와야 해요", name.position);
        }
        if (_isOp('(')) {
          throw ExpressionException(_methodCall(name.text), name.position);
        }
        expr = MemberExpr(expr, name.text, name.position);
      } else if (_isOp('[')) {
        final open = _next();
        final index = _conditional();
        _expect(']', '[ ] 로 칸 읽기');
        expr = IndexExpr(expr, index, open.position);
      } else {
        return expr;
      }
    }
  }

  WidgetExpr _primary() {
    final token = _next();
    switch (token.type) {
      case _TokenType.number:
      case _TokenType.string:
        return LiteralExpr(token.value, token.position);
      case _TokenType.ident:
        return switch (token.text) {
          'true' => LiteralExpr(true, token.position),
          'false' => LiteralExpr(false, token.position),
          'null' => LiteralExpr(null, token.position),
          _ =>
            _isOp('(')
                ? _call(token)
                : IdentifierExpr(token.text, token.position),
        };
      case _TokenType.op:
        if (token.text == '(') {
          final expr = _conditional();
          _expect(')', '괄호');
          return expr;
        }
        if (token.text == '[') return _listLiteral(token);
        throw ExpressionException(
          "'${token.text}' 가 올 자리가 아니에요",
          token.position,
        );
      case _TokenType.end:
        throw ExpressionException('식이 덜 끝났어요', token.position);
    }
  }

  WidgetExpr _listLiteral(_Token open) {
    final items = <WidgetExpr>[];
    if (!_accept(']')) {
      do {
        items.add(_conditional());
      } while (_accept(','));
      _expect(']', '목록 [a, b]');
    }
    return ListExpr(items, open.position);
  }

  WidgetExpr _call(_Token name) {
    final arity = WidgetExpressions.functions[name.text];
    if (arity == null) {
      throw ExpressionException("모르는 함수 '${name.text}'", name.position);
    }
    _next();
    final args = <WidgetExpr>[];
    if (!_accept(')')) {
      do {
        args.add(_conditional());
      } while (_accept(','));
      _expect(')', '${name.text}(...)');
    }
    final (low, high) = arity;
    if (args.length < low || (high != null && args.length > high)) {
      final expected = high == null
          ? '$low개 이상'
          : low == high
          ? '$low개'
          : '$low~$high개';
      throw ExpressionException(
        '${name.text}() 는 인자를 $expected 받아요 (${args.length}개 줌)',
        name.position,
      );
    }
    return CallExpr(name.text, args, name.position);
  }

  static String _methodCall(String name) => "'.$name(...)' 같은 메서드 호출은 못 써요";
}

abstract final class _Printer {
  static const _conditional = 1;
  static const _unary = 8;
  static const _postfix = 9;

  static const _binary = {
    '||': 2,
    '&&': 3,
    '==': 4,
    '!=': 4,
    '<': 5,
    '<=': 5,
    '>': 5,
    '>=': 5,
    '+': 6,
    '-': 6,
    '*': 7,
    '/': 7,
    '%': 7,
  };

  static String print(WidgetExpr expr, int minPrecedence) {
    final (text, precedence) = _render(expr);
    return precedence < minPrecedence ? '($text)' : text;
  }

  static (String, int) _render(WidgetExpr expr) => switch (expr) {
    LiteralExpr(:final value) => (_literal(value), _postfix),
    IdentifierExpr(:final name) => (name, _postfix),
    ListExpr(:final items) => (
      '[${items.map((e) => print(e, 0)).join(', ')}]',
      _postfix,
    ),
    MemberExpr(:final target, :final name) => (
      '${print(target, _postfix)}.$name',
      _postfix,
    ),
    IndexExpr(:final target, :final index) => (
      '${print(target, _postfix)}[${print(index, 0)}]',
      _postfix,
    ),
    CallExpr(:final function, :final args) => (
      '$function(${args.map((e) => print(e, 0)).join(', ')})',
      _postfix,
    ),
    UnaryExpr(:final operator, :final operand) => (
      '$operator${print(operand, _unary + 1)}',
      _unary,
    ),
    BinaryExpr(:final operator, :final left, :final right) => () {
      final precedence = _binary[operator]!;
      return (
        '${print(left, precedence)} $operator ${print(right, precedence + 1)}',
        precedence,
      );
    }(),
    ConditionalExpr(:final condition, :final whenTrue, :final whenFalse) => (
      '${print(condition, _conditional + 1)} ? ${print(whenTrue, 0)} : '
          '${print(whenFalse, _conditional)}',
      _conditional,
    ),
  };

  static String _literal(Object? value) => switch (value) {
    null => 'null',
    String() =>
      "'${value.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', '\\n').replaceAll('\t', '\\t')}'",
    num() => WidgetExpressions.formatNumber(value.toDouble()),
    _ => value.toString(),
  };
}

class _Evaluator {
  _Evaluator(this.env, this.today);

  final Map<String, Object?> env;
  final ExpressionDate today;
  var _steps = 0;

  static final _numberText = RegExp(r'^-?[0-9]+(\.[0-9]+)?$');

  Object? eval(WidgetExpr expr) {
    if (++_steps > WidgetExpressions.maxSteps) {
      throw ExpressionException(
        '계산이 너무 길어요 (최대 ${WidgetExpressions.maxSteps}단계)',
        expr.position,
      );
    }
    return switch (expr) {
      LiteralExpr(:final value) => WidgetExpressions.normalize(value),
      IdentifierExpr(:final name) => WidgetExpressions.normalize(env[name]),
      ListExpr(:final items) => [for (final item in items) eval(item)],
      MemberExpr(:final target, :final name) => _member(eval(target), name),
      IndexExpr(:final target, :final index) => _index(
        eval(target),
        eval(index),
      ),
      CallExpr() => _call(expr),
      UnaryExpr(:final operator, :final operand) => _unary(
        operator,
        eval(operand),
      ),
      BinaryExpr() => _binary(expr),
      ConditionalExpr(:final condition, :final whenTrue, :final whenFalse) =>
        WidgetExpressions.truthy(eval(condition))
            ? eval(whenTrue)
            : eval(whenFalse),
    };
  }

  Object? _unary(String operator, Object? value) {
    if (operator == '!') return !WidgetExpressions.truthy(value);
    return value is double ? -value : null;
  }

  Object? _member(Object? target, String name) => switch (target) {
    Map() => WidgetExpressions.normalize(target[name]),
    List() => name == 'length' ? target.length.toDouble() : null,
    String() => name == 'length' ? target.runes.length.toDouble() : null,
    _ => null,
  };

  Object? _index(Object? target, Object? key) {
    if (target is List &&
        key is double &&
        key == key.roundToDouble() &&
        key >= 0 &&
        key < target.length) {
      return WidgetExpressions.normalize(target[key.toInt()]);
    }
    if (target is Map && key is String) {
      return WidgetExpressions.normalize(target[key]);
    }
    return null;
  }

  Object? _binary(BinaryExpr expr) {
    switch (expr.operator) {
      case '&&':
        return WidgetExpressions.truthy(eval(expr.left)) &&
            WidgetExpressions.truthy(eval(expr.right));
      case '||':
        return WidgetExpressions.truthy(eval(expr.left)) ||
            WidgetExpressions.truthy(eval(expr.right));
    }
    final left = eval(expr.left);
    final right = eval(expr.right);
    switch (expr.operator) {
      case '==':
        return WidgetExpressions.valueEquals(left, right);
      case '!=':
        return !WidgetExpressions.valueEquals(left, right);
      case '<':
        final c = _compare(left, right);
        return c != null && c < 0;
      case '<=':
        final c = _compare(left, right);
        return c != null && c <= 0;
      case '>':
        final c = _compare(left, right);
        return c != null && c > 0;
      case '>=':
        final c = _compare(left, right);
        return c != null && c >= 0;
      case '+':
        if (left is String || right is String) {
          return _limited(
            WidgetExpressions.stringify(left) +
                WidgetExpressions.stringify(right),
            expr,
          );
        }
        if (left is double && right is double) return _finite(left + right);
        return null;
    }
    return _arithmetic(expr.operator, left, right);
  }

  int? _compare(Object? left, Object? right) {
    if (left is double && right is double) {
      return left < right
          ? -1
          : left > right
          ? 1
          : 0;
    }
    if (left is String && right is String) return left.compareTo(right);
    return null;
  }

  Object? _arithmetic(String operator, Object? left, Object? right) {
    if (left is! double || right is! double) return null;
    return switch (operator) {
      '-' => _finite(left - right),
      '*' => _finite(left * right),
      '/' => right == 0 ? null : _finite(left / right),
      '%' => right == 0 ? null : _finite(left.remainder(right)),
      _ => null,
    };
  }

  Object? _call(CallExpr expr) {
    if (expr.function == 'if') {
      return WidgetExpressions.truthy(eval(expr.args[0]))
          ? eval(expr.args[1])
          : eval(expr.args[2]);
    }
    final args = [for (final arg in expr.args) eval(arg)];
    final first = args.isEmpty ? null : args.first;
    Object? second() => args.length > 1 ? args[1] : null;
    switch (expr.function) {
      case 'round':
        final d = _decimals(second());
        if (d == null || first is! double) return null;
        return _Decimal.fromDouble(first).setScaleHalfUp(d).toDouble();
      case 'floor':
        return first is double ? first.floorToDouble() : null;
      case 'ceil':
        return first is double ? first.ceilToDouble() : null;
      case 'abs':
        return first is double ? first.abs() : null;
      case 'min':
        final values = _numbers(_spread(args));
        if (values == null || values.isEmpty) return null;
        return values.reduce((a, b) => b < a ? b : a);
      case 'max':
        final values = _numbers(_spread(args));
        if (values == null || values.isEmpty) return null;
        return values.reduce((a, b) => b > a ? b : a);
      case 'clamp':
        final x = args[0];
        final low = args[1];
        final high = args[2];
        if (x is double && low is double && high is double) {
          final capped = x < high ? x : high;
          return low > capped ? low : capped;
        }
        return null;
      case 'sum':
        if (first is! List) return null;
        final values = _numbers(first);
        return values?.fold<double>(0, (a, b) => a + b);
      case 'avg':
        if (first is! List) return null;
        final values = _numbers(first);
        if (values == null || values.isEmpty) return null;
        return values.fold<double>(0, (a, b) => a + b) / values.length;
      case 'len':
        return switch (first) {
          null => 0.0,
          String() => first.runes.length.toDouble(),
          List() => first.length.toDouble(),
          Map() => first.length.toDouble(),
          _ => null,
        };
      case 'str':
        return _limited(WidgetExpressions.stringify(first), expr);
      case 'num':
        return _toNumber(first);
      case 'fixed':
        final d = _decimals(second());
        if (d == null || first is! double) return null;
        return _Decimal.fromDouble(first).setScaleHalfUp(d).toPlainString();
      case 'format':
        if (first is double) return _grouped(first);
        return _limited(WidgetExpressions.stringify(first), expr);
      case 'pct':
        final d = _decimals(second());
        if (d == null || first is! double) return null;
        return '${_Decimal.fromDouble(first).movePointRight(2).setScaleHalfUp(d).toPlainString()}%';
      case 'includes':
        final needle = args[1];
        return switch (first) {
          List() => first.any((e) => WidgetExpressions.valueEquals(e, needle)),
          String() =>
            needle != null &&
                first.contains(WidgetExpressions.stringify(needle)),
          _ => false,
        };
      case 'join':
        if (first is! List) return null;
        final separator = args.length > 1
            ? WidgetExpressions.stringify(args[1])
            : ', ';
        return _limited(
          first.map(WidgetExpressions.stringify).join(separator),
          expr,
        );
      case 'daysUntil':
        if (first is! String) return null;
        final date = _parseDate(first);
        return date == null ? null : today.daysUntil(date).toDouble();
      case 'today':
        return today.toString();
    }
    return null;
  }

  static List<Object?> _spread(List<Object?> args) =>
      args.length == 1 && args.first is List ? args.first as List : args;

  /// Skips nulls; any other value that is not a number makes it null.
  static List<double>? _numbers(List<Object?> values) {
    final result = <double>[];
    for (final value in values) {
      if (value == null) continue;
      if (value is! double) return null;
      result.add(value);
    }
    return result;
  }

  static int? _decimals(Object? value) {
    if (value == null) return 0;
    if (value is double &&
        value == value.roundToDouble() &&
        value >= 0 &&
        value <= WidgetExpressions._maxDecimals) {
      return value.toInt();
    }
    return null;
  }

  static String _grouped(double value) {
    final plain = _Decimal.fromDouble(value)
        .setScaleHalfUp(2)
        .stripTrailingZeros()
        .toPlainString();
    final unsigned = plain.startsWith('-') ? plain.substring(1) : plain;
    final dot = unsigned.indexOf('.');
    final integer = dot < 0 ? unsigned : unsigned.substring(0, dot);
    final fraction = dot < 0 ? '' : unsigned.substring(dot);
    final grouped = StringBuffer();
    for (var i = 0; i < integer.length; i++) {
      if (i > 0 && (integer.length - i) % 3 == 0) grouped.write(',');
      grouped.write(integer[i]);
    }
    final sign = plain.startsWith('-') && RegExp('[1-9]').hasMatch(unsigned)
        ? '-'
        : '';
    return '$sign$grouped$fraction';
  }

  static double? _toNumber(Object? value) => switch (value) {
    double() => value,
    bool() => value ? 1.0 : 0.0,
    String() => () {
      final text = WidgetExpressions._trim(value).replaceAll(',', '');
      return _numberText.hasMatch(text) ? double.parse(text) : null;
    }(),
    _ => null,
  };

  static ExpressionDate? _parseDate(String text) {
    final trimmed = WidgetExpressions._trim(text);
    if (trimmed.length < 10) return null;
    return ExpressionDate.tryParse(trimmed.substring(0, 10));
  }

  static double? _finite(double value) => value.isFinite ? value : null;

  static String _limited(String text, WidgetExpr expr) {
    if (text.length > WidgetExpressions.maxStringLength) {
      throw ExpressionException(
        '결과 글이 너무 길어요 (최대 ${WidgetExpressions.maxStringLength}자)',
        expr.position,
      );
    }
    return text;
  }
}

/// A decimal number as Java's `BigDecimal(double.toString())`: the shortest
/// digits that name the double, so `round(1.005, 2)` is 1.01.
class _Decimal {
  _Decimal(this.unscaled, this.scale);

  /// The value is `unscaled × 10^-scale`.
  final BigInt unscaled;
  final int scale;

  factory _Decimal.fromDouble(double value) {
    var text = value.toString();
    var exponent = 0;
    final e = text.indexOf('e');
    if (e >= 0) {
      exponent = int.parse(text.substring(e + 1));
      text = text.substring(0, e);
    }
    final negative = text.startsWith('-');
    if (negative) text = text.substring(1);
    final dot = text.indexOf('.');
    final digits = dot < 0
        ? text
        : text.substring(0, dot) + text.substring(dot + 1);
    final fraction = dot < 0 ? 0 : text.length - dot - 1;
    var unscaled = BigInt.parse(digits);
    if (negative) unscaled = -unscaled;
    return _Decimal(unscaled, fraction - exponent);
  }

  static BigInt _pow10(int n) => BigInt.from(10).pow(n);

  _Decimal setScaleHalfUp(int newScale) {
    if (newScale >= scale) {
      return _Decimal(unscaled * _pow10(newScale - scale), newScale);
    }
    final divisor = _pow10(scale - newScale);
    final magnitude = unscaled.abs();
    var quotient = magnitude ~/ divisor;
    final remainder = magnitude.remainder(divisor);
    if (remainder * BigInt.two >= divisor) quotient += BigInt.one;
    return _Decimal(unscaled.isNegative ? -quotient : quotient, newScale);
  }

  _Decimal stripTrailingZeros() {
    if (unscaled == BigInt.zero) return _Decimal(BigInt.zero, 0);
    var value = unscaled;
    var newScale = scale;
    final ten = BigInt.from(10);
    while (value.remainder(ten) == BigInt.zero) {
      value = value ~/ ten;
      newScale--;
    }
    return _Decimal(value, newScale);
  }

  /// Java's `movePointRight`: the result's scale never goes below zero.
  _Decimal movePointRight(int n) {
    final newScale = scale - n;
    if (newScale >= 0) return _Decimal(unscaled, newScale);
    return _Decimal(unscaled * _pow10(-newScale), 0);
  }

  String toPlainString() {
    final negative = unscaled.isNegative;
    final digits = unscaled.abs().toString();
    String body;
    if (scale <= 0) {
      body = digits == '0' ? '0' : digits + '0' * -scale;
    } else if (digits.length > scale) {
      final split = digits.length - scale;
      body = '${digits.substring(0, split)}.${digits.substring(split)}';
    } else {
      body = '0.${'0' * (scale - digits.length)}$digits';
    }
    return negative ? '-$body' : body;
  }

  double toDouble() => double.parse(toPlainString());
}
