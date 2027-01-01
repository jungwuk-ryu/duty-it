import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_chart.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_duties.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_svg.dart';

/// Whether this app draws a widget whole, as the server means it. One from a
/// newer server, with a node, a chart or an expression this app does not
/// know, shows as the text the server made of it instead, as the server's
/// contract asks: drawn, it would leave something out without a word, or
/// show its `{{…}}`.
abstract final class WidgetSupport {
  /// The nodes this app draws: all those the server lists.
  static const nodeTypes = {
    // Layout
    'column',
    'row',
    'card',
    'section',
    'grid',
    'tabs',
    'accordion',
    'divider',
    'spacer',
    // Content
    'text',
    'markdown',
    'badge',
    'icon',
    'key_value',
    'list',
    'table',
    'stat',
    'stat_grid',
    'progress',
    'timeline',
    'callout',
    'chart',
    'countdown',
    'svg',
    'image',
    // Items
    'event_card',
    'job_card',
    'company_card',
    'volunteer_card',
    'entity_list',
    // Inputs
    'choice',
    'toggle',
    'slider',
    'number_input',
    'text_input',
    'checklist',
    'quiz',
    'button',
    // From the roster
    ...DutyWidgetData.nodeTypes,
    'duty_import',
  };

  /// Properties that hold an expression without braces.
  static const _expressions = {'visible', 'disabled', 'expr'};

  static bool draws(WidgetDocument document) =>
      document.unreadComputed.isEmpty && _node(document.root, 0);

  static bool _node(Map<String, dynamic> node, int depth) {
    // Drawn only down to here.
    if (depth > WidgetDocument.maxDepth) return true;
    final type = asText(node['type']);
    if (!nodeTypes.contains(type)) return false;
    if (type == 'chart' && !ChartData.kinds.contains(asText(node['kind']))) {
      return false;
    }
    if (DutyWidgetData.nodeTypes.contains(type)) {
      return DutyWidgetData.read(node) != null;
    }
    for (final MapEntry(:key, :value) in node.entries) {
      final known = switch ((type, key, value)) {
        ('svg', 'svg', final String svg) => _fills(svg),
        ('progress', 'value', final String source) => _parses(source),
        _ => _knows(value, key, depth),
      };
      if (!known) return false;
    }
    return true;
  }

  /// Whether this app knows all of [value], under [key] in a node: the nodes
  /// in its `children`, and the expressions in it.
  static bool _knows(Object? value, String key, int depth, [int nesting = 0]) {
    if (nesting > WidgetDocument.maxDepth) return true;
    return switch (value) {
      final String text when _expressions.contains(key) => _parses(text),
      final String text => !text.contains('{{') || _reads(text),
      final List<Object?> list when key == 'children' => list.every(
        (child) => switch (asJsonMap(child)) {
          final node? => _node(node, depth + 1),
          null => true,
        },
      ),
      final List<Object?> list => list.every(
        (item) => _knows(item, key, depth, nesting + 1),
      ),
      final Map<Object?, Object?> map => map.entries.every(
        (entry) => _knows(entry.value, '${entry.key}', depth, nesting + 1),
      ),
      _ => true,
    };
  }

  /// Whether [source], an expression without braces, reads. One left empty
  /// counts as none.
  static bool _parses(String source) {
    final trimmed = source.trim();
    if (trimmed.isEmpty) return true;
    try {
      WidgetExpressions.parse(trimmed);
      return true;
    } on ExpressionException {
      return false;
    }
  }

  /// Whether each `{{expression}}` in [text] reads.
  static bool _reads(String text) {
    try {
      WidgetExpressions.parseTemplate(text);
      return true;
    } on ExpressionException {
      return false;
    }
  }

  /// Whether each expression in a drawing reads, as it is filled in.
  static bool _fills(String svg) {
    var reads = true;
    SvgTemplate.fill(svg, (source) {
      reads = reads && _parses(source);
      return '';
    });
    return reads;
  }
}
