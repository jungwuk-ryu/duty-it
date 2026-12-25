import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One line of numbers in a chart. A missing value is null.
class ChartSeries {
  const ChartSeries(this.name, this.values);

  final String name;
  final List<double?> values;
}

/// What a chart node gives: its kind, labels and series.
class ChartData {
  ChartData({
    required this.kind,
    required this.labels,
    required this.series,
    this.unit,
    this.stacked = false,
  });

  /// The kinds this app draws.
  static const kinds = {'bar', 'line', 'pie', 'donut'};

  static ChartData? read(Map<String, dynamic> node) {
    final kind = asText(node['kind']);
    if (kind == null || !kinds.contains(kind)) return null;
    final labels = [
      for (final label in asJsonList(node['labels'])) asText(label) ?? '',
    ];
    if (labels.isEmpty) return null;
    final series = <ChartSeries>[];
    for (final (index, raw) in asJsonList(node['series']).indexed) {
      final map = asJsonMap(raw);
      if (map == null) continue;
      final values = [
        for (var i = 0; i < labels.length; i++)
          switch (asJsonList(map['values']).elementAtOrNull(i)) {
            final num value when value.isFinite => value.toDouble(),
            _ => null,
          },
      ];
      series.add(ChartSeries(asText(map['name']) ?? '계열 ${index + 1}', values));
    }
    if (series.isEmpty) return null;
    final unit = asText(node['unit'])?.trim();
    return ChartData(
      kind: kind,
      labels: labels,
      series: series.take(8).toList(),
      unit: unit == null || unit.isEmpty ? null : unit,
      stacked: asBool(node['stacked']) ?? false,
    );
  }

  final String kind;
  final List<String> labels;
  final List<ChartSeries> series;
  final String? unit;
  final bool stacked;

  bool get round => kind == 'pie' || kind == 'donut';

  /// The slices of a pie: the first series, without empty values.
  List<(int, double)> get slices => [
    for (final (index, value) in series.first.values.indexed)
      if (value != null && value > 0) (index, value),
  ];

  String format(double value, {bool withUnit = true}) {
    final text = _withCommas(value);
    final unit = this.unit;
    return withUnit && unit != null ? '$text$unit' : text;
  }

  static String _withCommas(double value) {
    final text = WidgetExpressions.formatNumber(
      (value * 100).roundToDouble() / 100,
    );
    final negative = text.startsWith('-');
    final body = negative ? text.substring(1) : text;
    final dot = body.indexOf('.');
    final whole = dot < 0 ? body : body.substring(0, dot);
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
      buffer.write(whole[i]);
    }
    return '${negative ? '-' : ''}$buffer${dot < 0 ? '' : body.substring(dot)}';
  }

  /// Short, for an axis: 1.2만, 3억.
  static String compact(double value) {
    final size = value.abs();
    if (size >= 1e8) {
      return '${WidgetExpressions.formatNumber(((value / 1e8) * 10).roundToDouble() / 10)}억';
    }
    if (size >= 1e4) {
      return '${WidgetExpressions.formatNumber(((value / 1e4) * 10).roundToDouble() / 10)}만';
    }
    return _withCommas(value);
  }
}

/// The series' colors, in order.
List<Color> chartColors(AssistantColors colors) => colors.dark
    ? const [
        Color(0xFFFF8A80),
        Color(0xFF8FA8FF),
        Color(0xFF5FD39A),
        Color(0xFFF6C06A),
        Color(0xFFB69CFF),
        Color(0xFF6FD3D3),
        Color(0xFFFF9EC4),
        Color(0xFFB0B6C0),
      ]
    : const [
        Color(0xFFC63C33),
        Color(0xFF395ADD),
        Color(0xFF0E7C4B),
        Color(0xFFE08A00),
        Color(0xFF7B5CD6),
        Color(0xFF1E9A9A),
        Color(0xFFD9467A),
        Color(0xFF6B7280),
      ];

/// A chart that grows in once, and shows the values where it is tapped.
class WidgetChart extends StatefulWidget {
  const WidgetChart({
    super.key,
    required this.data,
    required this.height,
    this.caption,
    this.animate = true,
  });

  final ChartData data;
  final double height;
  final String? caption;
  final bool animate;

  @override
  State<WidgetChart> createState() => _WidgetChartState();
}

class _WidgetChartState extends State<WidgetChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _grow,
    curve: AssistantMotion.arrive,
  );
  int? _selected;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.animate || AssistantMotion.reduced(context)) {
      _grow.value = 1;
    } else {
      _grow.forward();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  void _select(int? index) {
    if (index == _selected) index = null;
    if (index != null) HapticFeedback.selectionClick();
    setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final data = widget.data;
    final palette = chartColors(colors);
    final label = TextStyle(
      fontSize: 11,
      height: 1.2,
      color: colors.muted,
      fontWeight: FontWeight.w500,
    );
    final summary = _describe(data);
    final legend = data.round
        ? [
            for (final (index, value) in data.slices)
              (
                palette[index % palette.length],
                '${data.labels[index]} ${_percent(value, data)}',
              ),
          ]
        : data.series.length > 1
        ? [
            for (final (index, series) in data.series.indexed)
              (palette[index % palette.length], series.name),
          ]
        : const <(Color, String)>[];
    final caption = widget.caption?.trim();

    return Semantics(
      label: summary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.height,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, widget.height);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _select(_hit(details.localPosition, size)),
                  child: CustomPaint(
                    size: size,
                    painter: _ChartPainter(
                      data: data,
                      progress: _progress,
                      selected: _selected,
                      palette: palette,
                      colors: colors,
                      label: label,
                    ),
                  ),
                );
              },
            ),
          ),
          if (legend.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final (color, name) in legend)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          name,
                          style: label.copyWith(
                            fontSize: 12,
                            color: colors.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (caption != null && caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(caption, style: AssistantText.caption(colors)),
          ],
        ],
      ),
    );
  }

  static String _percent(double value, ChartData data) {
    final total = data.slices.fold<double>(0, (sum, slice) => sum + slice.$2);
    if (total <= 0) return '';
    return '${WidgetExpressions.formatNumber((value / total * 1000).roundToDouble() / 10)}%';
  }

  /// What a screen reader says in place of the chart.
  static String _describe(ChartData data) {
    final kind = switch (data.kind) {
      'bar' => '막대 차트',
      'line' => '선 차트',
      'pie' => '원 차트',
      _ => '도넛 차트',
    };
    final parts = <String>[];
    for (final series in data.series.take(data.round ? 1 : 8)) {
      final values = [
        for (final (index, value) in series.values.indexed)
          if (value != null) '${data.labels[index]} ${data.format(value)}',
      ];
      parts.add(
        data.series.length > 1 && !data.round
            ? '${series.name}: ${values.join(', ')}'
            : values.join(', '),
      );
    }
    return '$kind. ${parts.join('. ')}';
  }

  int? _hit(Offset position, Size size) {
    final data = widget.data;
    if (data.round) {
      final center = size.center(Offset.zero);
      final radius = math.min(size.width, size.height) / 2 - 8;
      final offset = position - center;
      if (offset.distance > radius + 8) return null;
      if (data.kind == 'donut' && offset.distance < radius * .58) return null;
      var angle = math.atan2(offset.dy, offset.dx) + math.pi / 2;
      if (angle < 0) angle += 2 * math.pi;
      final total = data.slices.fold<double>(0, (sum, slice) => sum + slice.$2);
      if (total <= 0) return null;
      var start = 0.0;
      for (final (index, value) in data.slices) {
        final sweep = value / total * 2 * math.pi;
        if (angle >= start && angle < start + sweep) return index;
        start += sweep;
      }
      return null;
    }
    final plot = _ChartPainter.plotRect(
      size,
      data,
      TextStyle(fontSize: 11, color: AssistantColors.of(context).muted),
    );
    if (position.dx < plot.left - 4 || position.dx > plot.right + 4) {
      return null;
    }
    final count = data.labels.length;
    final index = ((position.dx - plot.left) / plot.width * count).floor();
    return index.clamp(0, count - 1);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.data,
    required this.progress,
    required this.selected,
    required this.palette,
    required this.colors,
    required this.label,
  }) : super(repaint: progress);

  final ChartData data;
  final Animation<double> progress;
  final int? selected;
  final List<Color> palette;
  final AssistantColors colors;
  final TextStyle label;

  /// Painted text takes no font from the app around it, unlike [Text].
  static TextPainter _text(String text, TextStyle style, {double? maxWidth}) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(fontFamily: FontFamily.pretendard),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth ?? double.infinity);

  /// The lowest and highest value the axis shows, and its step.
  static (double, double, double) _scale(ChartData data) {
    var low = 0.0;
    var high = 0.0;
    if (data.stacked && data.kind == 'bar') {
      for (var i = 0; i < data.labels.length; i++) {
        var up = 0.0;
        var down = 0.0;
        for (final series in data.series) {
          final value = series.values[i] ?? 0;
          if (value >= 0) {
            up += value;
          } else {
            down += value;
          }
        }
        high = math.max(high, up);
        low = math.min(low, down);
      }
    } else {
      for (final series in data.series) {
        for (final value in series.values) {
          if (value == null) continue;
          high = math.max(high, value);
          low = math.min(low, value);
        }
      }
    }
    if (high == low) high = low + 1;
    final raw = (high - low) / 4;
    final magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final residual = raw / magnitude;
    final nice = residual > 5
        ? 10
        : residual > 2
        ? 5
        : residual > 1
        ? 2
        : 1;
    final step = nice * magnitude;
    return ((low / step).floor() * step, (high / step).ceil() * step, step);
  }

  static Rect plotRect(Size size, ChartData data, TextStyle label) {
    final (low, high, step) = _scale(data);
    var axis = 0.0;
    for (var value = low; value <= high + step / 2; value += step) {
      axis = math.max(axis, _text(ChartData.compact(value), label).width);
    }
    return Rect.fromLTRB(axis + 8, 10, size.width - 2, size.height - 22);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (data.round) {
      _paintPie(canvas, size);
    } else {
      _paintAxes(canvas, size);
    }
  }

  void _paintAxes(Canvas canvas, Size size) {
    final t = progress.value;
    final plot = plotRect(size, data, label);
    final (low, high, step) = _scale(data);
    double y(double value) =>
        plot.bottom - (value - low) / (high - low) * plot.height;

    // Grid and its numbers.
    final grid = Paint()
      ..color = colors.rule
      ..strokeWidth = 1;
    for (var value = low; value <= high + step / 2; value += step) {
      final at = y(value);
      _dashed(
        canvas,
        Offset(plot.left, at),
        Offset(plot.right, at),
        grid,
        solid: value == 0,
      );
      final text = _text(ChartData.compact(value), label);
      text.paint(
        canvas,
        Offset(plot.left - 8 - text.width, at - text.height / 2),
      );
    }

    final count = data.labels.length;
    final slot = plot.width / count;
    final selected = this.selected;
    if (selected != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            plot.left + slot * selected + 1,
            plot.top - 4,
            slot - 2,
            plot.height + 4,
          ),
          const Radius.circular(6),
        ),
        Paint()..color = colors.fill.withValues(alpha: .8),
      );
    }

    // Labels along the bottom, as many as fit.
    final room = math.max(1, (plot.width / 46).floor());
    final every = (count / room).ceil();
    for (var i = 0; i < count; i += every) {
      final text = _text(
        data.labels[i],
        label.copyWith(
          color: i == selected ? colors.text : label.color,
          fontWeight: i == selected ? FontWeight.w700 : label.fontWeight,
        ),
        maxWidth: slot * every - 2,
      );
      text.paint(
        canvas,
        Offset(plot.left + slot * (i + .5) - text.width / 2, plot.bottom + 6),
      );
    }

    if (data.kind == 'bar') {
      _paintBars(canvas, plot, slot, y, t);
    } else {
      _paintLines(canvas, plot, slot, y, t);
    }
    if (selected != null) _paintTip(canvas, size, plot, slot, selected);
  }

  void _paintBars(
    Canvas canvas,
    Rect plot,
    double slot,
    double Function(double) y,
    double t,
  ) {
    final groups = data.series.length;
    final zero = y(0);
    for (var i = 0; i < data.labels.length; i++) {
      // Each group rises a moment after the one before it.
      final delay = data.labels.length <= 1
          ? 0.0
          : i / data.labels.length * .35;
      final grow = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (data.stacked) {
        final width = math.min(28.0, slot * .56);
        final left = plot.left + slot * i + (slot - width) / 2;
        var up = 0.0;
        var down = 0.0;
        for (final (index, series) in data.series.indexed) {
          final value = series.values[i];
          if (value == null || value == 0) continue;
          final from = value >= 0 ? up : down;
          final to = from + value * grow;
          if (value >= 0) {
            up += value;
          } else {
            down += value;
          }
          final top = math.min(y(from), y(to));
          final bottom = math.max(y(from), y(to));
          final last =
              index == groups - 1 ||
              data.series.skip(index + 1).every((s) => (s.values[i] ?? 0) == 0);
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTRB(left, top, left + width, bottom),
              topLeft: Radius.circular(last ? 4 : 0),
              topRight: Radius.circular(last ? 4 : 0),
            ),
            Paint()..color = palette[index % palette.length],
          );
        }
      } else {
        final room = slot * .68;
        final width = math.min(26.0, room / groups);
        final start = plot.left + slot * i + (slot - width * groups) / 2;
        for (final (index, series) in data.series.indexed) {
          final value = series.values[i];
          if (value == null) continue;
          final to = y(value * grow);
          final left = start + width * index;
          final rect = Rect.fromLTRB(
            left + .5,
            math.min(zero, to),
            left + width - .5,
            math.max(zero, to),
          );
          final radius = Radius.circular(math.min(5, width / 2));
          canvas.drawRRect(
            value >= 0
                ? RRect.fromRectAndCorners(
                    rect,
                    topLeft: radius,
                    topRight: radius,
                  )
                : RRect.fromRectAndCorners(
                    rect,
                    bottomLeft: radius,
                    bottomRight: radius,
                  ),
            Paint()
              ..color = palette[index % palette.length].withValues(
                alpha: selected == null || selected == i ? 1 : .45,
              ),
          );
        }
      }
    }
  }

  void _paintLines(
    Canvas canvas,
    Rect plot,
    double slot,
    double Function(double) y,
    double t,
  ) {
    for (final (index, series) in data.series.indexed) {
      final color = palette[index % palette.length];
      // The line breaks where a value is missing.
      final parts = <List<Offset>>[[]];
      for (var i = 0; i < series.values.length; i++) {
        final value = series.values[i];
        if (value == null) {
          parts.add([]);
        } else {
          parts.last.add(Offset(plot.left + slot * (i + .5), y(value)));
        }
      }
      parts.removeWhere((points) => points.isEmpty);
      final path = Path();
      for (final points in parts) {
        path.addPolygon(points, false);
      }
      // A single line gets a soft fill under it.
      if (data.series.length == 1) {
        final area = Path();
        for (final points in parts) {
          area.addPolygon([
            ...points,
            Offset(points.last.dx, plot.bottom),
            Offset(points.first.dx, plot.bottom),
          ], true);
        }
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(
            plot.left,
            plot.top - 4,
            plot.left + plot.width * t,
            plot.bottom,
          ),
        );
        canvas.drawPath(
          area,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, plot.top),
              Offset(0, plot.bottom),
              [color.withValues(alpha: .22), color.withValues(alpha: 0)],
            ),
        );
        canvas.restore();
      }
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final metric in path.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * t), stroke);
      }
      final dots = Paint()..color = color;
      final ring = Paint()..color = colors.surface;
      for (var i = 0; i < series.values.length; i++) {
        final value = series.values[i];
        if (value == null) continue;
        final x = plot.left + slot * (i + .5);
        if (x > plot.left + plot.width * t + 1) continue;
        final point = Offset(x, y(value));
        final big = i == selected;
        canvas.drawCircle(point, big ? 5.5 : 3.5, ring);
        canvas.drawCircle(point, big ? 4 : 2.5, dots);
      }
    }
  }

  void _paintTip(Canvas canvas, Size size, Rect plot, double slot, int index) {
    final lines = <(Color?, String)>[(null, data.labels[index])];
    for (final (i, series) in data.series.indexed) {
      final value = series.values[index];
      lines.add((
        palette[i % palette.length],
        '${data.series.length > 1 ? '${series.name} ' : ''}${value == null ? '–' : data.format(value)}',
      ));
    }
    final painters = [
      for (final (color, text) in lines)
        _text(
          text,
          TextStyle(
            fontSize: 12,
            height: 1.35,
            fontWeight: color == null ? FontWeight.w700 : FontWeight.w600,
            color: colors.onStrong,
          ),
          maxWidth: 180,
        ),
    ];
    final width =
        painters.fold<double>(0, (w, p) => math.max(w, p.width)) + 24 + 12;
    final height = painters.fold<double>(0, (h, p) => h + p.height) + 14;
    final center = plot.left + slot * (index + .5);
    final left = (center - width / 2)
        .clamp(0.0, math.max(0.0, size.width - width))
        .toDouble();
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, plot.top - 6, width, height),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      box,
      Paint()..color = colors.strong.withValues(alpha: .94),
    );
    var top = box.top + 7;
    for (final (i, painter) in painters.indexed) {
      final color = lines[i].$1;
      var x = box.left + 12;
      if (color != null) {
        canvas.drawCircle(
          Offset(x + 4, top + painter.height / 2),
          3.5,
          Paint()..color = color,
        );
        x += 14;
      }
      painter.paint(canvas, Offset(x, top));
      top += painter.height;
    }
  }

  void _paintPie(Canvas canvas, Size size) {
    final t = progress.value;
    final slices = data.slices;
    final total = slices.fold<double>(0, (sum, slice) => sum + slice.$2);
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 8;
    if (total <= 0 || radius <= 0) return;
    final donut = data.kind == 'donut';
    var start = -math.pi / 2;
    final sweepAll = 2 * math.pi * t;
    final gap = slices.length > 1 ? .012 : 0.0;
    for (final (index, value) in slices) {
      final sweep = value / total * sweepAll;
      final chosen = index == selected;
      final mid = start + sweep / 2;
      final push = chosen
          ? Offset(math.cos(mid), math.sin(mid)) * 6
          : Offset.zero;
      final paint = Paint()
        ..color = palette[index % palette.length].withValues(
          alpha: selected == null || chosen ? 1 : .5,
        );
      final rect = Rect.fromCircle(center: center + push, radius: radius);
      if (donut) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * .42;
        canvas.drawArc(
          Rect.fromCircle(center: center + push, radius: radius * .79),
          start + gap,
          math.max(0, sweep - gap * 2),
          false,
          paint,
        );
      } else {
        canvas.drawArc(
          rect,
          start + gap,
          math.max(0, sweep - gap * 2),
          true,
          paint,
        );
      }
      start += sweep;
    }
    if (donut) {
      final chosen = selected;
      final value = chosen == null
          ? total
          : slices
                .firstWhere(
                  (slice) => slice.$1 == chosen,
                  orElse: () => (chosen, 0),
                )
                .$2;
      final title = _text(
        chosen == null ? '합계' : data.labels[chosen],
        TextStyle(
          fontSize: 12,
          color: colors.muted,
          fontWeight: FontWeight.w600,
        ),
        maxWidth: radius * 1.1,
      );
      final number = _text(
        data.format(value),
        TextStyle(
          fontSize: 18,
          color: colors.text,
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
        maxWidth: radius * 1.1,
      );
      final top = center.dy - (title.height + number.height) / 2;
      title.paint(canvas, Offset(center.dx - title.width / 2, top));
      number.paint(
        canvas,
        Offset(center.dx - number.width / 2, top + title.height),
      );
    } else if (selected != null) {
      final chosen = selected!;
      final value = slices
          .firstWhere((slice) => slice.$1 == chosen, orElse: () => (chosen, 0))
          .$2;
      final text = _text(
        '${data.labels[chosen]} ${data.format(value)}',
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.onStrong,
        ),
        maxWidth: size.width - 24,
      );
      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx, size.height - 14),
          width: text.width + 20,
          height: text.height + 10,
        ),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        box,
        Paint()..color = colors.strong.withValues(alpha: .94),
      );
      text.paint(canvas, Offset(box.left + 10, box.top + 5));
    }
  }

  void _dashed(
    Canvas canvas,
    Offset from,
    Offset to,
    Paint paint, {
    bool solid = false,
  }) {
    if (solid) {
      canvas.drawLine(from, to, paint);
      return;
    }
    const dash = 3.0;
    const space = 4.0;
    var x = from.dx;
    while (x < to.dx) {
      canvas.drawLine(
        Offset(x, from.dy),
        Offset(math.min(x + dash, to.dx), from.dy),
        paint,
      );
      x += dash + space;
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.selected != selected ||
      oldDelegate.colors.dark != colors.dark;
}
