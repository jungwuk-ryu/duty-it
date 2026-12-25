import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:flutter/foundation.dart';

/// A widget the assistant made, in the server's normal form:
/// `{"v":1, "id", "title"?, "state", "computed", "root", "entities"}`.
class WidgetDocument {
  WidgetDocument._({
    required this.id,
    required this.title,
    required this.state,
    required this.computed,
    required this.unreadComputed,
    required this.root,
    required this.entities,
  });

  /// Deeper than this, a widget is drawn only down to here.
  static const maxDepth = 24;

  /// Reads [json], or gives null for a widget this app cannot draw: one of a
  /// version after this app, or one without a root.
  static WidgetDocument? read(Map<String, dynamic>? json) {
    if (json == null) return null;
    final version = asInt(json['v']) ?? 1;
    if (version != 1) return null;
    final root = asJsonMap(json['root']);
    if (root == null || asText(root['type']) == null) return null;
    final state = <String, Object?>{
      for (final MapEntry(:key, :value)
          in (asJsonMap(json['state']) ?? const {}).entries)
        key: WidgetExpressions.normalize(value),
    };
    _fillInputs(root, state, 0);
    final entities = <String, Map<String, dynamic>>{
      for (final MapEntry(:key, :value)
          in (asJsonMap(json['entities']) ?? const {}).entries)
        if (asJsonMap(value) case final entity?) key: entity,
    };
    final title = asText(json['title'])?.trim();
    final unread = <String>{};
    return WidgetDocument._(
      id: asText(json['id']),
      title: title == null || title.isEmpty ? null : title,
      state: Map.unmodifiable(state),
      computed: _ordered(asJsonMap(json['computed']), unread),
      unreadComputed: Set.unmodifiable(unread),
      root: root,
      entities: entities,
    );
  }

  /// Whether [json] is a widget of a version after this app.
  static bool isNewer(Map<String, dynamic>? json) =>
      (asInt(json?['v']) ?? 1) > 1;

  /// Gives each input a starting value when the state has none for it, as
  /// the server does, so that no input is left unable to change.
  static void _fillInputs(
    Object? value,
    Map<String, Object?> state,
    int depth,
  ) {
    if (depth > maxDepth * 3) return;
    if (value is List) {
      for (final item in value) {
        _fillInputs(item, state, depth + 1);
      }
      return;
    }
    final node = asJsonMap(value);
    if (node == null) return;
    final bind = asText(node['bind']);
    if (bind != null && bind.isNotEmpty && !state.containsKey(bind)) {
      final start = switch (asText(node['type'])) {
        'toggle' => false,
        'text_input' => '',
        'checklist' => const <Object?>[],
        'choice' =>
          (asBool(node['multiple']) ?? false) ? const <Object?>[] : null,
        'slider' ||
        'number_input' => WidgetExpressions.normalize(node['min'] ?? 0),
        _ => #none,
      };
      if (start != #none) state[bind] = start;
    }
    for (final child in node.values) {
      if (child is List || child is Map) _fillInputs(child, state, depth + 1);
    }
  }

  /// Computed values in the order they can be worked out, each after those
  /// it reads, as the server orders them. One that does not parse, or that
  /// waits on itself, is left out and reads as null; those that do not
  /// parse are put in [unread].
  static List<(String, WidgetExpr)> _ordered(
    Map<String, dynamic>? raw,
    Set<String> unread,
  ) {
    if (raw == null) return const [];
    final parsed = <String, WidgetExpr>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final source = asText(value);
      if (source == null) continue;
      try {
        parsed[key] = WidgetExpressions.parse(source.trim());
      } on ExpressionException {
        // Reads as null.
        unread.add(key);
      }
    }
    final ordered = <(String, WidgetExpr)>[];
    final done = <String>{};
    final pending = parsed.keys.toList();
    while (pending.isNotEmpty) {
      final ready = [
        for (final key in pending)
          if (WidgetExpressions.identifiers(
            parsed[key]!,
          ).every((name) => !parsed.containsKey(name) || done.contains(name)))
            key,
      ];
      if (ready.isEmpty) break;
      for (final key in ready) {
        ordered.add((key, parsed[key]!));
        done.add(key);
        pending.remove(key);
      }
    }
    return List.unmodifiable(ordered);
  }

  final String? id;
  final String? title;

  /// The state as the widget starts.
  final Map<String, Object?> state;
  final List<(String, WidgetExpr)> computed;

  /// Computed values whose expressions this app cannot read, as one from a
  /// newer server: they read as null.
  final Set<String> unreadComputed;
  final Map<String, dynamic> root;

  /// Items the widget shows, by ref such as `job:12`, as the server filled
  /// them in when the answer was made.
  final Map<String, Map<String, dynamic>> entities;

  /// Whether any node below [node] is one of [types].
  static bool contains(Object? node, Set<String> types, [int depth = 0]) {
    if (depth > maxDepth) return false;
    if (node is Map) {
      if (types.contains(node['type'])) return true;
      for (final value in node.values) {
        if (value is Map || value is List) {
          if (contains(value, types, depth + 1)) return true;
        }
      }
    } else if (node is List) {
      for (final item in node) {
        if (contains(item, types, depth + 1)) return true;
      }
    }
    return false;
  }
}

/// How far the user got in a quiz, kept with the widget so that it outlives
/// scrolling away, and saved with what the user put in.
class QuizProgress {
  int index = 0;
  final Map<String, Object?> answers = {};
  bool finished = false;

  /// Anything was answered, or moved past.
  bool get started => index > 0 || finished || answers.isNotEmpty;

  void restart() {
    index = 0;
    answers.clear();
    finished = false;
  }

  /// Takes in [json], as [WidgetRuntime.exportInputs] gives it, in place of
  /// how far the quiz got.
  void read(Map<String, dynamic>? json) {
    restart();
    if (json == null) return;
    for (final MapEntry(:key, :value)
        in (asJsonMap(json['answers']) ?? const {}).entries) {
      answers[key] = WidgetExpressions.normalize(value);
    }
    index = (asInt(json['index']) ?? 0).clamp(0, WidgetRuntime._maxQuizIndex);
    finished = asBool(json['finished']) ?? false;
  }
}

/// A widget's values as the user changes them, and what is computed from
/// them. It lives as long as the chat does, so that what the user set stays
/// when the widget scrolls away and back.
class WidgetRuntime extends ChangeNotifier {
  WidgetRuntime(this.document) : _state = _copy(document.state) {
    _compute();
  }

  final WidgetDocument document;
  Map<String, Object?> _state;
  Map<String, Object?> _env = const {};

  /// Changes each time the state goes back to the start, for inputs that
  /// keep their own copy of a value.
  int resets = 0;

  /// What a node shows apart from the state, by the node's path: the tab
  /// that is open, a quiz's answers.
  final Map<String, Object?> ui = {};

  /// Called when the user changes what the widget holds: by an input, a
  /// button or a quiz. Not when it takes in what came from elsewhere.
  VoidCallback? onEdit;

  final _templates = <String, List<TemplatePart>?>{};
  final _expressions = <String, WidgetExpr?>{};

  static Map<String, Object?> _copy(Map<String, Object?> state) => {
    for (final MapEntry(:key, :value) in state.entries)
      key: WidgetExpressions.normalize(value),
  };

  /// The state and the computed values.
  Map<String, Object?> get env => _env;

  Object? value(String key) => _env[key];

  bool has(String key) => _state.containsKey(key);

  void _compute() {
    final env = <String, Object?>{..._state};
    final today = ExpressionDate.today();
    for (final (key, expr) in document.computed) {
      env[key] = _safely(
        () => WidgetExpressions.evaluate(expr, env, today: today),
      );
    }
    _env = Map.unmodifiable(env);
  }

  static Object? _safely(Object? Function() compute) {
    try {
      return compute();
    } catch (_) {
      // An expression that fails reads as null, as on the server.
      return null;
    }
  }

  /// Puts [value] in the state under [key]. Only names the state has can
  /// change: computed values follow from them.
  void set(String key, Object? value) {
    if (!_state.containsKey(key)) return;
    final next = WidgetExpressions.normalize(value);
    if (WidgetExpressions.valueEquals(_state[key], next)) return;
    _state = {..._state, key: next};
    _compute();
    notifyListeners();
    onEdit?.call();
  }

  /// Tells the widget that something in [ui] changed.
  void showChanged() => notifyListeners();

  /// A quiz in [ui] moved on as the user answered it.
  void quizChanged() => onEdit?.call();

  /// Takes the state back to how the widget started.
  void reset() {
    _state = _copy(document.state);
    resets++;
    _compute();
    notifyListeners();
    onEdit?.call();
  }

  /// How far the quiz at [path] got, made when first asked for.
  QuizProgress quiz(String path) {
    final kept = ui['$_quizKey$path'];
    if (kept is QuizProgress) return kept;
    return ui['$_quizKey$path'] = QuizProgress();
  }

  static const _quizKey = 'quiz:';

  // What the server keeps of what the user put in: more than this, it turns
  // the whole down. See the server's WidgetInputs.
  static const _maxKeys = 50;
  static const _maxText = 4000;
  static const _maxList = 60;
  static const _maxListText = 500;
  static const _maxQuizzes = 10;
  static const _maxAnswers = 30;
  static const _maxQuizIndex = 100;
  static final _keyPattern = RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]{0,31}$');
  static final _pathPattern = RegExp(
    r'^root(\.(\d{1,3}|t\d{1,2}|i\d{1,2})){0,14}$',
  );

  /// What the user put in, as the server keeps it for the widget: each
  /// value of the state, and how far each quiz got, by the quiz's path.
  /// Which tab or section is open stays on this phone. What the server
  /// would turn down is left out, so that the rest is kept.
  Map<String, Object?> exportInputs() {
    final state = <String, Object?>{};
    for (final MapEntry(:key, :value) in _state.entries) {
      if (state.length >= _maxKeys) break;
      if (!_keyPattern.hasMatch(key)) continue;
      final kept = _stateValue(value);
      if (kept != #none) state[key] = kept;
    }
    final quizzes = <String, Object?>{};
    for (final MapEntry(:key, :value) in ui.entries) {
      if (quizzes.length >= _maxQuizzes) break;
      if (!key.startsWith(_quizKey) || value is! QuizProgress) continue;
      final path = key.substring(_quizKey.length);
      if (!value.started || path.length > 120 || !_pathPattern.hasMatch(path)) {
        continue;
      }
      final answers = <String, Object?>{};
      for (final MapEntry(:key, :value) in value.answers.entries) {
        if (answers.length >= _maxAnswers) break;
        final kept = _scalar(value, _maxListText);
        if (key.trim().isEmpty || key.length > 40 || kept == #none) continue;
        answers[key] = kept;
      }
      quizzes[path] = {
        'answers': answers,
        'index': value.index.clamp(0, _maxQuizIndex),
        'finished': value.finished,
      };
    }
    return {'state': state, if (quizzes.isNotEmpty) 'quizzes': quizzes};
  }

  /// [value] as JSON the server keeps, or #none for one it would not.
  static Object? _stateValue(Object? value) {
    if (value is! List) return _scalar(value, _maxText);
    if (value.length > _maxList) return #none;
    final items = [for (final item in value) _scalar(item, _maxListText)];
    return items.contains(#none) ? #none : items;
  }

  static Object? _scalar(Object? value, int maxText) => switch (value) {
    null || bool() => value,
    String() => value.length <= maxText ? value : #none,
    // A whole number as one, as the server writes it.
    double() when value.isFinite =>
      value == value.roundToDouble() && value.abs() < 9007199254740992
          ? value.toInt()
          : value,
    int() => value,
    _ => #none,
  };

  /// Takes in what the user put in elsewhere, as [exportInputs] gives it, in
  /// place of all the widget holds: values not in it start over, as do
  /// quizzes. Names the widget does not have are left out. It is not an
  /// edit: nothing is saved for it.
  void importInputs(Map<String, dynamic> inputs) {
    final next = _copy(document.state);
    for (final MapEntry(:key, :value)
        in (asJsonMap(inputs['state']) ?? const {}).entries) {
      if (next.containsKey(key)) next[key] = WidgetExpressions.normalize(value);
    }
    _state = next;
    final quizzes = asJsonMap(inputs['quizzes']) ?? const {};
    for (final MapEntry(:key, :value) in ui.entries) {
      if (value is QuizProgress &&
          key.startsWith(_quizKey) &&
          !quizzes.containsKey(key.substring(_quizKey.length))) {
        value.restart();
      }
    }
    for (final MapEntry(:key, :value) in quizzes.entries) {
      quiz(key).read(asJsonMap(value));
    }
    _compute();
    notifyListeners();
  }

  /// Works out [source], an expression without braces. One that does not
  /// parse or fails gives null.
  Object? evaluate(String source, [Map<String, Object?>? extra]) {
    final expr = _expressions.putIfAbsent(source, () {
      try {
        return WidgetExpressions.parse(source.trim());
      } on ExpressionException {
        return null;
      }
    });
    if (expr == null) return null;
    final env = extra == null ? _env : {..._env, ...extra};
    return _safely(() => WidgetExpressions.evaluate(expr, env));
  }

  /// [template] with each `{{expression}}` worked out. Text that does not
  /// parse shows as it is. [escape] keeps what an expression gives from
  /// being read as markup, as in markdown.
  String text(
    Object? template, {
    Map<String, Object?>? extra,
    String Function(String value)? escape,
  }) {
    final source = switch (template) {
      String() => template,
      num() || bool() => WidgetExpressions.stringify(template),
      _ => null,
    };
    if (source == null) return '';
    if (!source.contains('{{')) return source;
    final parts = _templates.putIfAbsent(source, () {
      try {
        return WidgetExpressions.parseTemplate(source);
      } on ExpressionException {
        return null;
      }
    });
    if (parts == null) return source;
    final env = extra == null ? _env : {..._env, ...extra};
    final today = ExpressionDate.today();
    final buffer = StringBuffer();
    for (final part in parts) {
      switch (part) {
        case TemplateText(:final text):
          buffer.write(text);
        case TemplateExpression(:final expr):
          final value = _safely(
            () => WidgetExpressions.stringify(
              WidgetExpressions.evaluate(expr, env, today: today),
            ),
          );
          if (value is String) {
            buffer.write(escape == null ? value : escape(value));
          }
      }
    }
    return buffer.toString();
  }

  /// Whether an expression given as a node's `visible` or `disabled` holds.
  /// [fallback] is for a node that gives none.
  bool holds(Object? rule, {required bool fallback}) => switch (rule) {
    null => fallback,
    bool() => rule,
    String() when rule.trim().isEmpty => fallback,
    String() => WidgetExpressions.truthy(evaluate(rule)),
    _ => fallback,
  };

  bool visible(Map<String, dynamic> node) =>
      holds(node['visible'], fallback: true);
}

/// Something a widget's button or row does.
sealed class WidgetAction {
  const WidgetAction();

  /// The kinds of action this app carries out.
  static const types = {
    'set',
    'reset',
    'send',
    'open',
    'open_source',
    'add_to_calendar',
    'copy',
    'server',
  };

  /// The actions in [json], in order: a list, or one alone. One of a kind
  /// this app does not know stays, as an [UnknownAction]; one that lacks
  /// what it needs is left out.
  static List<WidgetAction> readAll(Object? json) {
    final items = json is List ? json : [json];
    return [
      for (final item in items)
        if (asJsonMap(item) case final map? when read(map) != null) read(map)!,
    ];
  }

  static WidgetAction? read(Map<String, dynamic> json) {
    final type = asText(json['type']);
    if (type == null) return null;
    if (!types.contains(type)) return UnknownAction(type);
    return _known(json, type);
  }

  static WidgetAction? _known(
    Map<String, dynamic> json,
    String type,
  ) => switch (type) {
    'set' when asText(json['key']) != null => SetAction(
      key: asText(json['key'])!,
      value: WidgetExpressions.normalize(json['value']),
      expr: asText(json['expr']),
    ),
    'reset' => const ResetAction(),
    'send' when asText(json['text']) != null => SendAction(
      asText(json['text'])!,
    ),
    'open'
        when asText(json['target']) != null || asText(json['page']) != null =>
      OpenAction(target: asText(json['target']), page: asText(json['page'])),
    'open_source' when asText(json['target']) != null => OpenSourceAction(
      asText(json['target'])!,
    ),
    'add_to_calendar' when asText(json['target']) != null => CalendarAction(
      asText(json['target'])!,
    ),
    'copy' when asText(json['text']) != null => CopyAction(
      asText(json['text'])!,
    ),
    'server' when asText(json['actionId']) != null => ServerAction(
      actionId: asText(json['actionId'])!,
      kind: asText(json['kind']),
      target: asText(json['target']),
      destructive: asBool(json['destructive']) ?? false,
    ),
    _ => null,
  };
}

/// An action from a newer server, which this app cannot carry out.
final class UnknownAction extends WidgetAction {
  const UnknownAction(this.type);

  final String type;
}

final class SetAction extends WidgetAction {
  const SetAction({required this.key, this.value, this.expr});

  final String key;
  final Object? value;

  /// Worked out when the action runs, in place of [value].
  final String? expr;
}

final class ResetAction extends WidgetAction {
  const ResetAction();
}

/// Asks the assistant [text], as if the user typed it.
final class SendAction extends WidgetAction {
  const SendAction(this.text);

  final String text;
}

/// Opens an item, such as `job:12`, or one of the app's pages.
final class OpenAction extends WidgetAction {
  const OpenAction({this.target, this.page});

  final String? target;
  final String? page;
}

/// Opens where an item was first posted.
final class OpenSourceAction extends WidgetAction {
  const OpenSourceAction(this.target);

  final String target;
}

/// Saves an event, or a job's deadline, to the phone's calendar.
final class CalendarAction extends WidgetAction {
  const CalendarAction(this.target);

  final String target;
}

final class CopyAction extends WidgetAction {
  const CopyAction(this.text);

  final String text;
}

/// A change the server makes for the user, such as a bookmark.
final class ServerAction extends WidgetAction {
  const ServerAction({
    required this.actionId,
    this.kind,
    this.target,
    this.destructive = false,
  });

  final String actionId;

  /// bookmark, unbookmark, subscribe or unsubscribe.
  final String? kind;
  final String? target;

  /// Asks the user once more before it runs.
  final bool destructive;
}

/// An item a widget refers to, such as `job:12`.
class EntityRef {
  const EntityRef(this.kind, this.id);

  static EntityRef? parse(String? ref) {
    if (ref == null) return null;
    final separator = ref.indexOf(':');
    if (separator <= 0) return null;
    final id = int.tryParse(ref.substring(separator + 1));
    if (id == null || id <= 0) return null;
    return EntityRef(ref.substring(0, separator), id);
  }

  /// event, job, company or volunteer.
  final String kind;
  final int id;

  String get key => '$kind:$id';

  @override
  bool operator ==(Object other) =>
      other is EntityRef && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => key;
}
