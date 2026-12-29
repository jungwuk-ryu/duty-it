import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_confirm.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_actions.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_views.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_chart.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_duties.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_inputs.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_quiz.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_svg.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_support.dart';
import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// A widget the assistant made, drawn in its answer. One this app cannot
/// draw shows as the text the server made of it.
class AssistantWidgetView extends StatefulWidget {
  const AssistantWidgetView({
    super.key,
    required this.turn,
    required this.slot,
    required this.part,
    required this.handlers,
  });

  final ChatTurn turn;
  final int slot;
  final WidgetPart part;
  final TurnHandlers handlers;

  @override
  State<AssistantWidgetView> createState() => _AssistantWidgetViewState();
}

class _AssistantWidgetViewState extends State<AssistantWidgetView> {
  WidgetRuntime? _runtime;

  /// The widget is from a newer server than this app knows.
  bool _newer = false;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(AssistantWidgetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.part.widget, widget.part.widget) ||
        oldWidget.turn != widget.turn ||
        oldWidget.slot != widget.slot) {
      _bind();
    }
  }

  void _bind() {
    WidgetDocument? document;
    try {
      document = WidgetDocument.read(widget.part.widget);
      _newer = document == null
          ? WidgetDocument.isNewer(widget.part.widget)
          : !WidgetSupport.draws(document);
      if (_newer) document = null;
    } catch (_) {
      document = null;
      _newer = false;
    }
    if (document == null) {
      _runtime = null;
      return;
    }
    final kept = widget.turn.partState[widget.slot];
    if (kept is WidgetRuntime && kept.document.id == document.id) {
      _runtime = kept;
      return;
    }
    final turn = widget.turn;
    final chat = widget.handlers.chat;
    final runtime = WidgetRuntime(document);
    // What the user put in before, here or on another phone, shows again;
    // what they put in from now on is saved.
    final saved = document.id == null ? null : turn.widgetInputs[document.id];
    if (saved != null) runtime.importInputs(saved.inputs);
    runtime.onEdit = () => chat.widgetEdited(turn, runtime);
    turn.partState[widget.slot] = runtime;
    _runtime = runtime;
  }

  Widget _importButton() => PillButton(
    label: '근무표 넣기',
    icon: Icons.photo_camera_rounded,
    onPressed: () => widget.handlers.bringInDuties(widget.turn.userText),
  );

  @override
  Widget build(BuildContext context) {
    final runtime = _runtime;
    final fallback = widget.part.fallbackText.trim();
    // Text in the widget names items by ref: by what the answer calls them.
    final names = EntityNames({
      ...widget.turn.entities,
      ...?runtime?.document.entities,
    }, elsewhere: widget.handlers.chat.entity);
    if (runtime == null) {
      if (fallback.isNotEmpty) {
        return AssistantMarkdown(
          text: fallback,
          onLink: widget.handlers.openLink,
          refs: names,
        );
      }
      // Nothing to show in its place: say where it can be seen.
      if (!_newer) return const SizedBox.shrink();
      return NoticeView(
        notice: const NoticePart(
          level: 'info',
          code: '',
          text: '이 내용은 앱을 업데이트하면 볼 수 있어요.',
        ),
        onAsk: widget.handlers.ask,
        question: widget.turn.userText,
      );
    }
    final document = runtime.document;
    final root = document.root;
    // A button by itself needs no card around it.
    if (root['type'] == 'duty_import') {
      return Align(alignment: Alignment.centerLeft, child: _importButton());
    }
    final flatten = root['type'] == 'card';
    final quiz = _soleQuiz(root);
    final title =
        document.title ??
        _named(flatten ? root['title'] : null) ??
        _named(quiz?.node['title']);
    final duties = DutyWidgetData.read(root);

    return AssistantCard(
      child: ListenableBuilder(
        listenable: runtime,
        builder: (context, _) {
          final nodes = _NodeBuilder(
            context: context,
            runtime: runtime,
            handlers: widget.handlers,
            names: names,
            firstTime: (key) =>
                widget.turn.live &&
                widget.turn.shown.add('w${widget.slot}:$key'),
            titledQuiz: quiz?.path,
          );
          Widget body;
          try {
            body = flatten
                ? nodes.column(root['children'], 'root', 1, gap: 12)
                : nodes.build(root, 'root', 0);
          } catch (error, stack) {
            _report(error, stack, 'drawing a widget');
            body = AssistantMarkdown(
              text: fallback,
              onLink: widget.handlers.openLink,
              refs: names,
            );
          }
          // Made by the AI, as all the chat is: it goes without saying.
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null && title.isNotEmpty) ...[
                  _Title(title, duties: duties),
                  const SizedBox(height: 14),
                ],
                body,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// What a widget is of, with what is known of its [duties] at a glance.
class _Title extends StatelessWidget {
  const _Title(this.title, {this.duties});

  final String title;
  final DutyWidgetData? duties;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final text = Text(
      AppUtils.keepWords(title),
      style: TextStyle(
        fontSize: 16,
        height: 1.45,
        fontWeight: FontWeight.w700,
        color: colors.text,
      ),
    );
    final duties = this.duties;
    if (duties == null) return text;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 2,
      children: [
        text,
        Text(
          AppUtils.keepWords(duties.beside),
          semanticsLabel: duties.spokenBeside ?? '',
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            fontWeight: FontWeight.w600,
            color: colors.secondary,
          ),
        ),
      ],
    );
  }
}

/// A quiz that is all a widget holds, alone or in a card: the card is
/// named for it, so that its title shows once.
({String path, Map<String, dynamic> node})? _soleQuiz(
  Map<String, dynamic> root,
) {
  if (root['type'] == 'quiz') return (path: 'root', node: root);
  if (root['type'] != 'card') return null;
  final children = asJsonList(root['children']);
  final only = children.length == 1 ? asJsonMap(children.single) : null;
  if (only == null || only['type'] != 'quiz') return null;
  return (path: 'root.0', node: only);
}

/// A title as text, or null when there is none to show.
String? _named(Object? value) {
  final text = asText(value)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// A node that fails to draw is left out for the user, and told about while
/// developing.
void _report(Object error, StackTrace stack, String doing) {
  assert(() {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'assistant widgets',
        context: ErrorDescription(doing),
      ),
    );
    return true;
  }());
}

const _gaps = {'none': 0.0, 'xs': 4.0, 'sm': 8.0, 'md': 12.0, 'lg': 20.0};

const _icons = <String, IconData>{
  'calendar': Icons.calendar_today_rounded,
  'clock': Icons.schedule_rounded,
  'location': Icons.place_rounded,
  'money': Icons.payments_rounded,
  'hospital': Icons.local_hospital_rounded,
  'briefcase': Icons.work_rounded,
  'school': Icons.school_rounded,
  'heart': Icons.favorite_rounded,
  'star': Icons.star_rounded,
  'bookmark': Icons.bookmark_rounded,
  'bell': Icons.notifications_rounded,
  'check': Icons.check_circle_rounded,
  'warning': Icons.warning_amber_rounded,
  'info': Icons.info_rounded,
  'search': Icons.search_rounded,
  'user': Icons.person_rounded,
  'people': Icons.groups_rounded,
  'chart': Icons.insert_chart_rounded,
  'book': Icons.menu_book_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'lightning': Icons.bolt_rounded,
  'gift': Icons.card_giftcard_rounded,
  'phone': Icons.call_rounded,
  'link': Icons.link_rounded,
};

IconData? widgetIcon(Object? name) => _icons[asText(name)];

/// Builds the nodes of one widget, from its runtime's values.
class _NodeBuilder {
  _NodeBuilder({
    required this.context,
    required this.runtime,
    required this.handlers,
    required this.names,
    required this.firstTime,
    this.titledQuiz,
  });

  final BuildContext context;
  final WidgetRuntime runtime;
  final TurnHandlers handlers;

  /// What the answer calls the items its text names by ref.
  final EntityNames names;

  /// The first time [key] shows in a live answer, to play its entrance once.
  final bool Function(String key) firstTime;

  /// Where the quiz is whose title the card shows, if one is.
  final String? titledQuiz;

  late final AssistantColors colors = AssistantColors.of(context);
  late final WidgetActions actions = WidgetActions(
    context: context,
    runtime: runtime,
    handlers: handlers,
  );

  WidgetDocument get document => runtime.document;

  Widget build(Object? raw, String path, int depth) {
    final node = asJsonMap(raw);
    if (node == null || depth > WidgetDocument.maxDepth) {
      return const SizedBox.shrink();
    }
    final type = asText(node['type']) ?? '';
    Widget built;
    try {
      built = _node(node, type, path, depth);
    } catch (error, stack) {
      _report(error, stack, 'drawing a $type node');
      built = const SizedBox.shrink();
    }
    return KeyedSubtree(key: ValueKey(path), child: built);
  }

  /// [raw]'s children, each under its own path; a child with a `visible`
  /// rule opens and closes in place as the rule changes. When [stacked],
  /// postings, events and the like that follow one another are ruled apart
  /// as the rows of one list are, so that no list seems to run on.
  List<Widget> _children(
    Object? raw,
    String path,
    int depth, {
    double gap = 0,
    bool stacked = false,
  }) {
    final list = asJsonList(raw);
    final out = <Widget>[];
    var afterRows = false;
    for (final (index, child) in list.indexed) {
      final node = asJsonMap(child);
      if (node == null) continue;
      final childPath = '$path.$index';
      final hasRule = node.containsKey('visible');
      final shown = runtime.visible(node);
      if (!hasRule && !shown) continue;
      // A posting or the like the server could not fill in takes no room.
      if (_noEntities(node)) continue;
      Widget item = build(node, childPath, depth + 1);
      final rows = stacked && _entityRows(node);
      if (rows && afterRows) {
        item = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_rowRule(), item],
        );
      } else if (gap > 0 && out.isNotEmpty) {
        item = Padding(
          padding: EdgeInsets.only(top: gap),
          child: item,
        );
      }
      afterRows = rows;
      if (hasRule) {
        item = _Reveal(
          key: ValueKey('reveal:$childPath'),
          shown: shown,
          child: item,
        );
      }
      out.add(item);
    }
    return out;
  }

  Widget column(
    Object? raw,
    String path,
    int depth, {
    double gap = 12,
    CrossAxisAlignment align = CrossAxisAlignment.stretch,
  }) => Column(
    crossAxisAlignment: align,
    mainAxisSize: MainAxisSize.min,
    children: _children(raw, path, depth, gap: gap, stacked: true),
  );

  /// Whether [node] is for postings, events and the like, and none of
  /// those it names came with the answer.
  bool _noEntities(Map<String, dynamic> node) => switch (node['type']) {
    'event_card' ||
    'job_card' ||
    'company_card' ||
    'volunteer_card' => EntityItem.of(document, node['ref']) == null,
    'entity_list' => !asJsonList(
      node['items'],
    ).any((raw) => EntityItem.of(document, asJsonMap(raw)?['ref']) != null),
    _ => false,
  };

  /// Whether [node] shows postings, events and the like as rows.
  static bool _entityRows(Map<String, dynamic> node) => switch (node['type']) {
    'event_card' || 'job_card' || 'company_card' || 'volunteer_card' => true,
    'entity_list' => asText(node['layout']) != 'carousel',
    _ => false,
  };

  /// The line between two rows of postings, events and the like.
  Widget _rowRule() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Container(height: 1, color: colors.hairline),
  );

  double _gap(Object? value, double fallback) =>
      _gaps[asText(value)] ?? fallback;

  Widget _node(Map<String, dynamic> node, String type, String path, int depth) {
    switch (type) {
      case 'column':
        final align = switch (asText(node['align'])) {
          'start' => CrossAxisAlignment.start,
          'center' => CrossAxisAlignment.center,
          'end' => CrossAxisAlignment.end,
          _ => CrossAxisAlignment.stretch,
        };
        return column(
          node['children'],
          path,
          depth,
          gap: _gap(node['gap'], 12),
          align: align,
        );
      case 'row':
        return _row(node, path, depth);
      case 'card':
        return _card(node, path, depth);
      case 'section':
        return _section(node, path, depth);
      case 'grid':
        return _grid(node, path, depth);
      case 'tabs':
        return _tabs(node, path, depth);
      case 'accordion':
        return _accordion(node, path, depth);
      case 'divider':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Container(height: 1, color: colors.hairline),
        );
      case 'spacer':
        return SizedBox(height: _gap(node['size'], 12));
      case 'text':
        return _text(node);
      case 'markdown':
        return AssistantMarkdown(
          text: runtime.text(node['value'], escape: escapeMarkdown),
          style: AssistantMarkdownStyle.of(context, size: 14.5),
          onLink: handlers.openLink,
          refs: names,
        );
      case 'badge':
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: _badge(runtime.text(node['label']), asText(node['tone'])),
        );
      case 'icon':
        final size = switch (asText(node['size'])) {
          'sm' => 16.0,
          'lg' => 28.0,
          _ => 20.0,
        };
        final tone = asText(node['tone']);
        return Icon(
          widgetIcon(node['name']) ?? Icons.circle_outlined,
          size: size,
          color: tone == null || tone == 'default'
              ? colors.accent
              : colors.ink(tone),
        );
      case 'image':
        final item = EntityItem.of(document, node['ref']);
        return item == null
            ? const SizedBox.shrink()
            : EntityPoster(item: item);
      case 'key_value':
        return _keyValue(node);
      case 'list':
        return _list(node);
      case 'table':
        return _table(node);
      case 'stat':
        return _stat(node);
      case 'stat_grid':
        return _statGrid(node);
      case 'progress':
        return _progress(node);
      case 'timeline':
        return _timeline(node);
      case 'callout':
        return _callout(node);
      case 'chart':
        final data = ChartData.read(node);
        if (data == null) return const SizedBox.shrink();
        return WidgetChart(
          data: data,
          height: (asInt(node['height']) ?? 200).clamp(120, 400).toDouble(),
          caption: asText(node['caption']),
          animate: firstTime('chart:$path'),
        );
      case 'countdown':
        final raw = asText(node['to'])?.trim() ?? '';
        final to = widgetInstant(raw);
        if (to == null) return const SizedBox.shrink();
        return WidgetCountdown(
          to: to,
          day: raw.contains('T') ? null : ExpressionDate.tryParse(raw),
          label: asText(node['label']),
          endedText: asText(node['endedText']),
        );
      case 'svg':
        final raw = asText(node['svg']);
        if (raw == null) return const SizedBox.shrink();
        final filled = SvgTemplate.fill(
          raw,
          (source) => WidgetExpressions.stringify(runtime.evaluate(source)),
        );
        return WidgetSvg(
          svg: SvgTemplate.theme(filled, colors),
          alt: asText(node['alt']) ?? '그림',
          height: (asInt(node['height']) ?? 200).clamp(60, 600).toDouble(),
          animate: firstTime('svg:$path'),
        );
      case 'event_card' || 'job_card' || 'company_card' || 'volunteer_card':
        final item = EntityItem.of(document, node['ref']);
        if (item == null) return const SizedBox.shrink();
        return EntityRow(
          item: item,
          toast: handlers.toast,
          note: asText(node['note']),
          compact: asText(node['variant']) == 'compact',
        );
      case 'entity_list':
        return _entityList(node);
      case 'choice':
        return WidgetChoice(node: node, runtime: runtime);
      case 'toggle':
        return WidgetToggle(node: node, runtime: runtime);
      case 'slider':
        return WidgetSlider(node: node, runtime: runtime);
      case 'number_input':
        return WidgetNumberInput(node: node, runtime: runtime);
      case 'text_input':
        return WidgetTextInput(node: node, runtime: runtime);
      case 'checklist':
        return WidgetChecklist(node: node, runtime: runtime);
      case 'quiz':
        final data = QuizData.read(node);
        if (data == null) return const SizedBox.shrink();
        return WidgetQuiz(
          data: data,
          progress: runtime.quiz(path),
          onChanged: runtime.quizChanged,
          onReview: (wrong) => _review(data, wrong),
          showTitle: path != titledQuiz,
          keepInView: handlers.keepInView,
        );
      case 'button':
        return _button(node);
      case 'duty_month' || 'days_off':
        return switch (DutyWidgetData.read(node)) {
          final DutyMonthData data => DutyMonthView(data),
          final DaysOffData data => DaysOffView(data, onOpen: handlers.openDay),
          null => const SizedBox.shrink(),
        };
    }
    return const SizedBox.shrink();
  }

  void _review(QuizData data, List<QuizQuestion> wrong) {
    final list = [
      for (final question in wrong)
        '${question.prompt} (정답: ${question.rightChoice?.label ?? '-'})',
    ];
    final prompt = data.reviewPrompt;
    final text = prompt == null
        ? '방금 푼 퀴즈에서 틀린 문제의 개념을 쉽게 다시 설명해 줘: ${list.join(' / ')}'
        : runtime.text(prompt, extra: {'wrong': list});
    if (text.trim().isNotEmpty) handlers.ask(text.trim());
  }

  Widget _row(Map<String, dynamic> node, String path, int depth) {
    final gap = _gap(node['gap'], 8);
    final children = _children(node['children'], path, depth);
    if (asBool(node['wrap']) ?? false) {
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: switch (asText(node['align'])) {
          'center' => WrapAlignment.center,
          'end' => WrapAlignment.end,
          'spaceBetween' => WrapAlignment.spaceBetween,
          _ => WrapAlignment.start,
        },
        children: children,
      );
    }
    final align = asText(node['align']);
    return Row(
      mainAxisAlignment: switch (align) {
        'center' => MainAxisAlignment.center,
        'end' => MainAxisAlignment.end,
        'spaceBetween' => MainAxisAlignment.spaceBetween,
        _ => MainAxisAlignment.start,
      },
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) SizedBox(width: gap),
          Flexible(child: child),
        ],
      ],
    );
  }

  Widget _card(Map<String, dynamic> node, String path, int depth) {
    final tone = asText(node['tone']);
    final surface = tone == null || tone == 'default'
        ? colors.subtleFill
        : colors.tone(tone).$2;
    final title = asText(node['title'])?.trim();
    final subtitle = asText(node['subtitle'])?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title.isNotEmpty)
            Text(
              AppUtils.keepWords(title),
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                fontWeight: FontWeight.w700,
                color: colors.ink(tone),
              ),
            ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              AppUtils.keepWords(subtitle),
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: colors.secondary,
              ),
            ),
          ],
          if ((title ?? '').isNotEmpty || (subtitle ?? '').isNotEmpty)
            const SizedBox(height: 10),
          column(node['children'], path, depth, gap: 10),
        ],
      ),
    );
  }

  Widget _section(Map<String, dynamic> node, String path, int depth) {
    final title = asText(node['title'])?.trim();
    final subtitle = asText(node['subtitle'])?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title.isNotEmpty)
          Text(
            AppUtils.keepWords(title),
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
        if (subtitle != null && subtitle.isNotEmpty)
          Text(
            AppUtils.keepWords(subtitle),
            style: TextStyle(fontSize: 13, height: 1.5, color: colors.muted),
          ),
        if ((title ?? '').isNotEmpty || (subtitle ?? '').isNotEmpty)
          const SizedBox(height: 10),
        column(node['children'], path, depth, gap: 10),
      ],
    );
  }

  Widget _grid(Map<String, dynamic> node, String path, int depth) {
    final columns = (asInt(node['columns']) ?? 2).clamp(2, 4);
    final children = _children(node['children'], path, depth);
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth < 300 && columns > 2 ? 2 : columns;
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (count - 1)) / count;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }

  Widget _tabs(Map<String, dynamic> node, String path, int depth) {
    final tabs = [for (final tab in asJsonList(node['tabs'])) ?asJsonMap(tab)];
    if (tabs.isEmpty) return const SizedBox.shrink();
    return WidgetTabs(
      labels: [for (final tab in tabs) asText(tab['label']) ?? ''],
      selected: (runtime.ui['tabs:$path'] as int? ?? 0).clamp(
        0,
        tabs.length - 1,
      ),
      onSelect: (index) {
        runtime.ui['tabs:$path'] = index;
        runtime.showChanged();
      },
      builder: (index) =>
          column(tabs[index]['children'], '$path.t$index', depth + 1, gap: 12),
    );
  }

  Widget _accordion(Map<String, dynamic> node, String path, int depth) {
    final items = [
      for (final item in asJsonList(node['items'])) ?asJsonMap(item),
    ];
    final open = runtime.ui.putIfAbsent('accordion:$path', () {
      final expanded = asInt(node['expanded']);
      return <int>{?expanded};
    }) as Set<int>;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed) ...[
          if (index > 0) Container(height: 1, color: colors.hairline),
          WidgetFold(
            title: asText(item['title']) ?? '',
            open: open.contains(index),
            onToggle: () {
              HapticFeedback.selectionClick();
              if (!open.remove(index)) open.add(index);
              runtime.showChanged();
            },
            keepInView: handlers.keepInView,
            child: column(
              item['children'],
              '$path.i$index',
              depth + 1,
              gap: 10,
            ),
          ),
        ],
      ],
    );
  }

  TextStyle _textStyle(Map<String, dynamic> node) {
    final tone = asText(node['tone']);
    final style = asText(node['style']);
    var result = switch (style) {
      'title' => TextStyle(
        fontSize: 18,
        height: 1.4,
        fontWeight: FontWeight.w700,
        color: colors.text,
      ),
      'subtitle' => TextStyle(
        fontSize: 15.5,
        height: 1.45,
        fontWeight: FontWeight.w700,
        color: colors.text,
      ),
      'caption' => TextStyle(
        fontSize: 12,
        height: 1.5,
        fontWeight: FontWeight.w500,
        color: colors.muted,
      ),
      'label' => TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: colors.secondary,
      ),
      'mono' => TextStyle(
        fontSize: 13.5,
        height: 1.5,
        fontFamily: 'Menlo',
        fontFamilyFallback: const ['Roboto Mono', 'monospace'],
        color: colors.text,
      ),
      _ => AssistantText.body(colors).copyWith(fontSize: 15, height: 1.65),
    };
    if (tone != null && tone != 'default') {
      result = result.copyWith(color: colors.ink(tone));
    }
    final weight = switch (asText(node['weight'])) {
      'regular' => FontWeight.w400,
      'medium' => FontWeight.w500,
      'bold' => FontWeight.w700,
      _ => null,
    };
    if (weight != null) result = result.copyWith(fontWeight: weight);
    return result;
  }

  Widget _text(Map<String, dynamic> node) {
    final maxLines = asInt(node['maxLines']);
    return Text(
      AppUtils.keepWords(runtime.text(node['value'])),
      style: _textStyle(node),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: switch (asText(node['align'])) {
        'center' => TextAlign.center,
        'end' => TextAlign.end,
        _ => TextAlign.start,
      },
    );
  }

  Widget _badge(String label, String? tone) {
    final (ink, surface) = colors.tone(tone ?? 'muted');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
    );
  }

  Widget _keyValue(Map<String, dynamic> node) {
    final items = [
      for (final item in asJsonList(node['items'])) ?asJsonMap(item),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed) ...[
          if (index > 0) Container(height: 1, color: colors.hairline),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    asText(item['label']) ?? '',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      fontWeight: FontWeight.w500,
                      color: colors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Text(
                    runtime.text(item['value']),
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: colors.ink(asText(item['tone'])),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _list(Map<String, dynamic> node) {
    final items = [
      for (final item in asJsonList(node['items'])) ?asJsonMap(item),
    ];
    final ordered = asBool(node['ordered']) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed) ...[
          if (index > 0) Container(height: 1, color: colors.hairline),
          _listRow(item, index, ordered),
        ],
      ],
    );
  }

  Widget _listRow(Map<String, dynamic> item, int index, bool ordered) {
    final title = runtime.text(item['title']);
    final subtitle = runtime.text(item['subtitle']).trim();
    final trailing = runtime.text(item['trailing']).trim();
    final icon = widgetIcon(item['icon']);
    final rowActions = WidgetAction.readAll(item['action']);
    final target = asText(item['target']);
    final VoidCallback? onTap = rowActions.isNotEmpty
        ? () => unawaited(actions.run(rowActions))
        : target != null
        ? () => actions.openTarget(target)
        : null;
    Widget? leading;
    if (ordered) {
      final side = math.max(
        24.0,
        MediaQuery.textScalerOf(context).scale(12) * 1.5,
      );
      leading = Container(
        width: side,
        height: side,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: colors.fill, shape: BoxShape.circle),
        child: Text(
          '${index + 1}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: colors.secondary,
          ),
        ),
      );
    } else if (icon != null) {
      leading = Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: colors.accentSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 17, color: colors.accent),
      );
    }
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          if (leading != null) ...[leading, const SizedBox(width: 12)],
          Expanded(
            child: _WithTrailing(
              trailing: trailing,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppUtils.keepWords(title),
                    style: TextStyle(
                      fontSize: _WithTrailing.titleSize,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      AppUtils.keepWords(subtitle),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: colors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.disabled),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: Pressable(onTap: onTap, scale: .985, child: row),
    );
  }

  Widget _table(Map<String, dynamic> node) {
    final columns = [
      for (final column in asJsonList(node['columns'])) ?asJsonMap(column),
    ];
    if (columns.isEmpty) return const SizedBox.shrink();
    final rows = [for (final row in asJsonList(node['rows'])) ?asJsonMap(row)];
    final highlight = asInt(node['highlightRow']);
    final caption = asText(node['caption'])?.trim();
    TextAlign alignOf(Map<String, dynamic> column) =>
        switch (asText(column['align'])) {
          'center' => TextAlign.center,
          'end' => TextAlign.end,
          _ => TextAlign.start,
        };
    Widget cell(
      Object? value,
      Map<String, dynamic> column, {
      required bool header,
      required bool strong,
      VoidCallback? onTap,
    }) {
      final map = asJsonMap(value);
      final text = header
          ? asText(column['label']) ?? ''
          : runtime.text(map == null ? value : map['text']);
      final tone = map == null ? null : asText(map['tone']);
      final bold = map == null ? false : asBool(map['bold']) ?? false;
      final child = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text(
          text,
          textAlign: alignOf(column),
          style: header
              ? TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: colors.secondary,
                )
              : TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  fontWeight: bold || strong
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: colors.ink(tone),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
        ),
      );
      return onTap == null
          ? child
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: child,
            );
    }

    final table = Table(
      defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: colors.hairline)),
      children: [
        TableRow(
          decoration: BoxDecoration(color: colors.subtleFill),
          children: [
            for (final column in columns)
              cell(null, column, header: true, strong: false),
          ],
        ),
        for (final (index, row) in rows.indexed)
          TableRow(
            decoration: index == highlight
                ? BoxDecoration(color: colors.accentSurface)
                : null,
            children: [
              for (final column in columns)
                cell(
                  row[asText(column['key']) ?? ''],
                  column,
                  header: false,
                  strong: index == highlight,
                  onTap: switch (asText(row['_target'])) {
                    final target? => () => actions.openTarget(target),
                    null => null,
                  },
                ),
            ],
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: table,
              ),
            ),
          ),
        ),
        if (caption != null && caption.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(caption, style: AssistantText.caption(colors)),
        ],
      ],
    );
  }

  Widget _stat(Map<String, dynamic> item) {
    final tone = asText(item['tone']);
    final icon = widgetIcon(item['icon']);
    final caption = runtime.text(item['caption']).trim();
    final value = runtime.text(item['value']);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: tone == 'primary' ? colors.accentSurface : colors.subtleFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: colors.ink(
                    tone == null || tone == 'default' ? 'muted' : tone,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  asText(item['label']) ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          RollingText(
            value,
            style: TextStyle(
              fontSize: 22,
              height: 1.3,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
              color: colors.ink(tone),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (caption.isNotEmpty)
            Text(
              caption,
              style: TextStyle(fontSize: 12, height: 1.5, color: colors.muted),
            ),
        ],
      ),
    );
  }

  Widget _statGrid(Map<String, dynamic> node) {
    final items = [
      for (final item in asJsonList(node['items'])) ?asJsonMap(item),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = items.length == 3 && constraints.maxWidth >= 340
            ? 3
            : (items.length == 1 ? 1 : 2);
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (count - 1)) / count;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(width: width, child: _stat(item)),
          ],
        );
      },
    );
  }

  Widget _progress(Map<String, dynamic> node) {
    final raw = node['value'];
    final number = switch (raw) {
      final num value => value.toDouble(),
      final String source => switch (runtime.evaluate(source)) {
        final num value => value.toDouble(),
        _ => 0.0,
      },
      _ => 0.0,
    };
    final value = number.isFinite ? number.clamp(0.0, 1.0) : 0.0;
    final tone = asText(node['tone']);
    final ink = tone == null || tone == 'default'
        ? colors.accent
        : colors.ink(tone);
    final label = runtime.text(node['label']).trim();
    return Semantics(
      label: label.isEmpty ? '진행률' : label,
      value: '${(value * 100).round()}%',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.secondary,
                  ),
                ),
              ),
              Text(
                '${(value * 100).round()}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: AssistantMotion.reduced(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 700),
              curve: AssistantMotion.arrive,
              builder: (context, shown, _) => LinearProgressIndicator(
                value: shown,
                minHeight: 8,
                color: ink,
                backgroundColor: colors.fill,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeline(Map<String, dynamic> node) {
    final items = [
      for (final item in asJsonList(node['items'])) ?asJsonMap(item),
    ];
    final today = ExpressionDate.today();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed)
          _timelineRow(
            item,
            today,
            first: index == 0,
            last: index == items.length - 1,
          ),
      ],
    );
  }

  Widget _timelineRow(
    Map<String, dynamic> item,
    ExpressionDate today, {
    required bool first,
    required bool last,
  }) {
    final raw = asText(item['date']) ?? '';
    final date = ExpressionDate.tryParse(
      raw.length >= 10 ? raw.substring(0, 10) : raw,
    );
    final past = date != null && date.compareTo(today) < 0;
    final isToday = date != null && date.compareTo(today) == 0;
    final tone = asText(item['tone']);
    final dot = tone == null || tone == 'default'
        ? (past ? colors.disabled : colors.accent)
        : colors.ink(tone);
    final subtitle = runtime.text(item['subtitle']).trim();
    final target = asText(item['target']);
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: 8,
                  color: first ? Colors.transparent : colors.rule,
                ),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: isToday ? dot : colors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: dot, width: 2.5),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : colors.rule,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday ? '오늘 · ${_dateLabel(raw)}' : _dateLabel(raw),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      fontWeight: FontWeight.w700,
                      color: isToday ? colors.accent : colors.muted,
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(runtime.text(item['title'])),
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                      color: past ? colors.secondary : colors.text,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      AppUtils.keepWords(subtitle),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: colors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (target != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.disabled,
              ),
            ),
        ],
      ),
    );
    if (target == null) return row;
    return Pressable(
      onTap: () => actions.openTarget(target),
      scale: .985,
      child: row,
    );
  }

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  static String _dateLabel(String raw) {
    final instant = widgetInstant(raw);
    if (instant == null) return raw;
    final kst = instant.seoulWallTime;
    final day = '${kst.month}월 ${kst.day}일 (${_weekdays[kst.weekday - 1]})';
    if (!raw.contains('T')) return day;
    return '$day ${kst.hour.toString().padLeft(2, '0')}:${kst.minute.toString().padLeft(2, '0')}';
  }

  Widget _callout(Map<String, dynamic> node) {
    final kind = asText(node['tone']) ?? 'info';
    final (icon, tone) = switch (kind) {
      'tip' => (Icons.lightbulb_rounded, 'primary'),
      'success' => (Icons.check_circle_rounded, 'success'),
      'warning' => (Icons.warning_amber_rounded, 'warning'),
      'danger' => (Icons.error_rounded, 'danger'),
      _ => (Icons.info_rounded, 'info'),
    };
    final (ink, surface) = colors.tone(tone);
    final title = asText(node['title'])?.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 14, 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: ink),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null && title.isNotEmpty)
                  Text(
                    AppUtils.keepWords(title),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                Text(
                  AppUtils.keepWords(runtime.text(node['text'])),
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: colors.dark ? colors.text : colors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _entityList(Map<String, dynamic> node) {
    final items = <(EntityItem, String?)>[
      for (final raw in asJsonList(node['items']))
        if (asJsonMap(raw) case final map?)
          if (EntityItem.of(document, map['ref']) case final item?)
            (item, asText(map['note'])),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final title = asText(node['title'])?.trim();
    final carousel = asText(node['layout']) == 'carousel';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title.isNotEmpty) ...[
          Text(
            AppUtils.keepWords(title),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (carousel)
          EntityCarousel(items: items, toast: handlers.toast)
        else
          for (final (index, (item, note)) in items.indexed) ...[
            if (index > 0) _rowRule(),
            EntityRow(item: item, toast: handlers.toast, note: note),
          ],
      ],
    );
  }

  Widget _button(Map<String, dynamic> node) {
    final list = WidgetAction.readAll(node['action']);
    final label = runtime.text(node['label']).trim();
    final disabled =
        runtime.holds(node['disabled'], fallback: false) || list.isEmpty;
    final server = list.whereType<ServerAction>().firstOrNull;
    final style = asText(node['style']) ?? 'primary';
    final full = asBool(node['fullWidth']) ?? false;
    final icon = widgetIcon(node['icon']);
    Widget button(ActionState? state) => WidgetButton(
      label: label,
      style: style,
      icon: icon,
      fullWidth: full,
      busy: state?.status == ActionStatus.running,
      doneText: state?.status == ActionStatus.done
          ? (state?.message ?? '처리했어요')
          : null,
      onPressed: disabled ? null : () => unawaited(actions.run(list)),
    );
    final aligned = server == null
        ? button(null)
        : Obx(() => button(handlers.chat.actions[server.actionId]));
    return full
        ? aligned
        : Align(alignment: AlignmentDirectional.centerStart, child: aligned);
  }
}

/// A `YYYY-MM-DD` or `YYYY-MM-DDTHH:mm` time in Seoul, or null for one that
/// does not read.
DateTime? widgetInstant(String? raw) {
  final text = raw?.trim();
  if (text == null || text.isEmpty) return null;
  try {
    return parseEventTimestamp(text);
  } on FormatException {
    return null;
  }
}

/// A list row's texts with [trailing] at their end, or under them where it
/// would leave them only a letter or two a line.
class _WithTrailing extends StatelessWidget {
  const _WithTrailing({required this.trailing, required this.child});

  static const titleSize = 14.5;

  final String trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (trailing.isEmpty) return child;
    final style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: AssistantColors.of(context).secondary,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final painter = TextPainter(
          text: TextSpan(
            text: trailing,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        const gap = 10.0;
        final left = constraints.maxWidth - gap - painter.width;
        painter.dispose();
        if (left < scaler.scale(titleSize) * 5) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              child,
              const SizedBox(height: 2),
              Text(AppUtils.keepWords(trailing), style: style),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: child),
            const SizedBox(width: gap),
            Text(trailing, style: style),
          ],
        );
      },
    );
  }
}

/// Opens and closes its room as [shown] changes.
class _Reveal extends StatelessWidget {
  const _Reveal({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = AssistantMotion.reduced(context);
    return AppAnimatedSize(
      duration: const Duration(milliseconds: 340),
      curve: AssistantMotion.arrive,
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 260),
        opacity: shown ? 1 : 0,
        child: shown ? child : const SizedBox(width: double.infinity),
      ),
    );
  }
}

/// Carries out a widget's actions in order. One that fails, or that the
/// user decides against, ends the run.
class WidgetActions {
  WidgetActions({
    required this.context,
    required this.runtime,
    required this.handlers,
  });

  final BuildContext context;
  final WidgetRuntime runtime;
  final TurnHandlers handlers;

  AssistantChatController get _chat => handlers.chat;

  EntityItem _item(String target) =>
      EntityItem.of(runtime.document, target) ??
      EntityItem(
        EntityRef.parse(target) ?? const EntityRef('unknown', 0),
        const {},
      );

  void openTarget(String target) {
    final item = _item(target);
    if (item.id <= 0) return;
    AssistantEntities.open(item, toast: handlers.toast);
  }

  /// Whether this app can do [action], rather than it being one from a
  /// newer server: a kind of action, a page or a kind of item this app
  /// does not have.
  bool _can(WidgetAction action) => switch (action) {
    UnknownAction() => false,
    OpenAction(:final page?) => AssistantEntities.pages.contains(page),
    OpenAction(:final target?) => _opens(target),
    OpenSourceAction(:final target) =>
      _item(target).sourceUrl != null || _opens(target),
    _ => true,
  };

  bool _opens(String target) => switch (EntityRef.parse(target)) {
    final ref? => AssistantEntities.kinds.contains(ref.kind),
    // Nothing to open: left as it was.
    null => true,
  };

  Future<void> run(List<WidgetAction> actions) async {
    // None runs, so that the rest do not do half of what the button means.
    if (!actions.every(_can)) {
      handlers.toast('앱을 업데이트하면 쓸 수 있어요.');
      return;
    }
    for (final action in actions) {
      switch (action) {
        case SetAction(:final key, :final value, :final expr):
          runtime.set(key, expr == null ? value : runtime.evaluate(expr));
        case ResetAction():
          runtime.reset();
        case SendAction(:final text):
          final question = runtime.text(text).trim();
          if (question.isNotEmpty) handlers.ask(question);
        case OpenAction(:final target, :final page):
          if (page != null) {
            AssistantEntities.openPage(page);
          } else if (target != null) {
            openTarget(target);
          }
        case OpenSourceAction(:final target):
          await AssistantEntities.openSource(
            _item(target),
            toast: handlers.toast,
          );
        case CalendarAction(:final target):
          if (!context.mounted) return;
          await AssistantEntities.addToCalendar(
            context,
            _item(target),
            toast: handlers.toast,
          );
        case CopyAction(:final text):
          await Clipboard.setData(ClipboardData(text: runtime.text(text)));
          handlers.toast('복사했어요', done: true);
        case ServerAction(
          :final actionId,
          :final kind,
          :final target,
          :final destructive,
        ):
          if (destructive && !await _confirm(kind)) return;
          final result = await _chat.runAction(
            actionId,
            kind: kind,
            target: target,
          );
          if (result == null || !result.done) {
            final failed = _chat.actions[actionId];
            if (result != null || failed?.status == ActionStatus.failed) {
              handlers.toast(
                result?.message ?? failed?.message ?? '처리하지 못했어요. 다시 눌러 주세요.',
              );
            }
            return;
          }
          if (result.message.isNotEmpty) {
            handlers.toast(result.message, done: true);
          }
        case UnknownAction():
          // Caught before any ran.
          return;
      }
    }
  }

  Future<bool> _confirm(String? kind) {
    final (question, confirm) = switch (kind) {
      'unbookmark' => ('북마크를 해제할까요?', '해제하기'),
      'unsubscribe' => ('알림 구독을 해지할까요?', '해지하기'),
      _ => ('이대로 진행할까요?', '진행하기'),
    };
    return showAssistantConfirm(
      context,
      title: question,
      message: '듀잇 AI가 대신 처리해요.',
      confirmLabel: confirm,
    );
  }
}

/// A button in a widget, which shows its server action running and done.
class WidgetButton extends StatelessWidget {
  const WidgetButton({
    super.key,
    required this.label,
    required this.style,
    required this.onPressed,
    this.icon,
    this.fullWidth = false,
    this.busy = false,
    this.doneText,
  });

  final String label;

  /// primary, secondary, ghost or danger.
  final String style;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool fullWidth;
  final bool busy;

  /// What the server said once it did it: the button rests on it.
  final String? doneText;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final done = doneText != null;
    final (background, foreground) = switch (style) {
      _ when done => (colors.successSurface, colors.success),
      'secondary' => (colors.fill, colors.text),
      'ghost' => (Colors.transparent, colors.accentInk),
      'danger' => (colors.tone('danger').$2, colors.tone('danger').$1),
      _ => (
        colors.accent,
        colors.dark ? const Color(0xFF2A1210) : Colors.white,
      ),
    };
    final enabled = onPressed != null && !busy && !done;
    final content = Row(
      mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        else if (done)
          Icon(Icons.check_rounded, size: 17, color: foreground)
        else if (icon != null)
          Icon(icon, size: 17, color: foreground),
        if (busy || done || icon != null) const SizedBox(width: 7),
        Flexible(
          child: Text(
            done ? doneText! : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ),
      ],
    );
    final onTap = enabled
        ? () {
            HapticFeedback.lightImpact();
            onPressed!();
          }
        : null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: done ? doneText : label,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onPressed == null && !done ? .45 : 1,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: AssistantMotion.press,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
              border: style == 'ghost' && !done
                  ? Border.all(color: colors.cardBorder)
                  : null,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Text that rolls to its new value, as a number changing in a calculator.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final reduced = AssistantMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 280),
      switchInCurve: AssistantMotion.arrive,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .35),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [...previous, ?current],
      ),
      child: Text(text, key: ValueKey(text), style: style),
    );
  }
}

/// Counts down to a moment, each second.
class WidgetCountdown extends StatefulWidget {
  const WidgetCountdown({
    super.key,
    required this.to,
    this.day,
    this.label,
    this.endedText,
  });

  final DateTime to;

  /// Set when only a day was given: it counts days, as D-n, not seconds.
  final ExpressionDate? day;
  final String? label;
  final String? endedText;

  @override
  State<WidgetCountdown> createState() => _WidgetCountdownState();
}

class _WidgetCountdownState extends State<WidgetCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(Duration(seconds: widget.day == null ? 1 : 30), (
      _,
    ) {
      if (!mounted) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _days(AssistantColors colors, ExpressionDate day) {
    final label = widget.label?.trim();
    final days = ExpressionDate.today().daysUntil(day);
    final ended = days < 0;
    final text = ended
        ? (widget.endedText ?? '끝났어요')
        : days == 0
        ? 'D-Day'
        : 'D-${days.toString().padLeft(2, '0')}';
    return Semantics(
      label:
          '${label ?? '남은 날'}: ${ended
              ? text
              : days == 0
              ? '오늘이에요'
              : '$days일 남았어요'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: colors.subtleFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            if (label != null && label.isNotEmpty) ...[
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.secondary,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: ended ? 18 : 28,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: ended
                    ? colors.muted
                    : (days <= 3 ? colors.accentInk : colors.text),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${day.month}월 ${day.day}일',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final day = widget.day;
    if (day != null) return _days(colors, day);
    final left = widget.to.difference(DateTime.now());
    if (left.isNegative) _timer?.cancel();
    final label = widget.label?.trim();
    final ended = left.isNegative;
    final days = left.inDays;
    final hours = left.inHours % 24;
    final minutes = left.inMinutes % 60;
    final seconds = left.inSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    final spoken = ended
        ? (widget.endedText ?? '끝났어요')
        : '${days > 0 ? '$days일 ' : ''}$hours시간 $minutes분 남았어요';
    final unit = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.muted,
    );
    final number = TextStyle(
      fontSize: 24,
      height: 1.2,
      fontWeight: FontWeight.w800,
      color: colors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget block(String value, String name) => Column(
      children: [
        RollingText(value, style: number),
        Text(name, style: unit),
      ],
    );
    return Semantics(
      label: '${label ?? '남은 시간'}: $spoken',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: colors.subtleFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            if (label != null && label.isNotEmpty) ...[
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.secondary,
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (ended)
              Text(
                widget.endedText ?? '끝났어요',
                style: number.copyWith(fontSize: 18, color: colors.muted),
              )
            else
              // Half a row, as in a grid, is narrower than this.
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      if (days > 0) ...[
                        block('$days', '일'),
                        const SizedBox(width: 14),
                      ],
                      block(two(hours), '시간'),
                      const SizedBox(width: 14),
                      block(two(minutes), '분'),
                      const SizedBox(width: 14),
                      block(two(seconds), '초'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tabs over their own content, which changes softly.
class WidgetTabs extends StatelessWidget {
  const WidgetTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.builder,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.fill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth / labels.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 320),
                    curve: AssistantMotion.arrive,
                    left: width * selected,
                    top: 0,
                    bottom: 0,
                    width: width,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: colors.softShadow,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final (index, label) in labels.indexed)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: index == selected,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (index == selected) return;
                                HapticFeedback.selectionClick();
                                onSelect(index);
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 36,
                                ),
                                child: Center(
                                  heightFactor: 1,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: index == selected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: index == selected
                                          ? colors.text
                                          : colors.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        AppAnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: AssistantMotion.arrive,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 260),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey(selected),
              child: builder(selected),
            ),
          ),
        ),
      ],
    );
  }
}

/// A title that opens to show what is under it.
class WidgetFold extends StatelessWidget {
  const WidgetFold({
    super.key,
    required this.title,
    required this.open,
    required this.onToggle,
    required this.child,
    this.keepInView,
  });

  final String title;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  /// Brings the fold into sight once it has opened.
  final void Function(BuildContext target)? keepInView;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppUtils.keepWords(title),
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    curve: AssistantMotion.arrive,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: colors.icon,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AppAnimatedSize(
          duration: const Duration(milliseconds: 340),
          curve: AssistantMotion.arrive,
          alignment: Alignment.topCenter,
          onEnd: () {
            if (open) keepInView?.call(context);
          },
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: child,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
