import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:vector_graphics_compiler/vector_graphics_compiler.dart' as vg;

/// Fills in a drawing's `{{expressions}}`, as the server's contract says: an
/// expression's source is read with its XML entities undone, and what it
/// gives is escaped for XML. An attribute whose expression gives `url(`, a
/// colon or a backslash is left out, so that a value typed into the widget
/// cannot become a link.
abstract final class SvgTemplate {
  static String fill(String svg, String Function(String source) evaluate) {
    if (!svg.contains('{{')) return svg;
    final out = StringBuffer();
    var index = 0;
    while (index < svg.length) {
      final open = svg.indexOf('<', index);
      final textEnd = open < 0 ? svg.length : open;
      if (textEnd > index) {
        out.write(_text(svg.substring(index, textEnd), evaluate));
      }
      if (open < 0) break;
      final close = _tagEnd(svg, open);
      final tag = svg.substring(open, close);
      out.write(tag.contains('{{') ? _tag(tag, evaluate) : tag);
      index = close;
    }
    return out.toString();
  }

  /// Where the tag that starts at [open] ends: after its `>`, outside quotes.
  static int _tagEnd(String svg, int open) {
    String? quote;
    for (var i = open + 1; i < svg.length; i++) {
      final char = svg[i];
      if (quote != null) {
        if (char == quote) quote = null;
      } else if (char == '"' || char == "'") {
        quote = char;
      } else if (char == '>') {
        return i + 1;
      }
    }
    return svg.length;
  }

  static final _attribute = RegExp(
    r'''(\s+)([A-Za-z_:][-A-Za-z0-9_:.]*)(\s*=\s*)(?:"([^"]*)"|'([^']*)')''',
  );

  static String _tag(String tag, String Function(String source) evaluate) =>
      tag.replaceAllMapped(_attribute, (match) {
        final value = match[4] ?? match[5] ?? '';
        if (!value.contains('{{')) return match[0]!;
        var unsafe = false;
        final filled = _replace(value, (source) {
          final result = evaluate(_unescape(source));
          if (result.contains('url(') ||
              result.contains(':') ||
              result.contains(r'\')) {
            unsafe = true;
          }
          return _escape(result);
        });
        if (unsafe) return '';
        return '${match[1]}${match[2]}${match[3]}"$filled"';
      });

  static String _text(String text, String Function(String source) evaluate) =>
      text.contains('{{')
      ? _replace(text, (source) => _escape(evaluate(_unescape(source))))
      : text;

  static String _replace(String text, String Function(String source) fill) {
    final out = StringBuffer();
    var index = 0;
    while (index < text.length) {
      final open = text.indexOf('{{', index);
      if (open < 0) {
        out.write(text.substring(index));
        break;
      }
      final close = text.indexOf('}}', open + 2);
      if (close < 0) {
        out.write(text.substring(index));
        break;
      }
      out
        ..write(text.substring(index, open))
        ..write(fill(text.substring(open + 2, close)));
      index = close + 2;
    }
    return out.toString();
  }

  static String _unescape(String text) => text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');

  static String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static final _token = RegExp(
    r'@(primary|text|muted|surface|success|warning|danger|accent)\b',
  );

  /// Puts the app's colors in place of the color tokens.
  static String theme(String svg, AssistantColors colors) =>
      svg.replaceAllMapped(_token, (match) {
        final color = switch (match[1]) {
          'primary' => colors.accent,
          'text' => colors.text,
          'muted' => colors.muted,
          'surface' => colors.surface,
          'success' => colors.success,
          'warning' =>
            colors.dark ? const Color(0xFFF6C06A) : const Color(0xFFE08A00),
          'danger' => colors.tone('danger').$1,
          _ => colors.dark ? const Color(0xFF8FA8FF) : const Color(0xFF395ADD),
        };
        final rgb = color.toARGB32() & 0xFFFFFF;
        return '#${rgb.toRadixString(16).padLeft(6, '0')}';
      });
}

/// A drawing read from SVG, ready to paint.
class _Drawing {
  _Drawing(this.instructions)
    : paths = [for (final path in instructions.paths) _path(path)];

  final vg.VectorInstructions instructions;
  final List<ui.Path> paths;

  static ui.Path _path(vg.Path source) {
    final path = ui.Path()
      ..fillType = source.fillType == vg.PathFillType.evenOdd
          ? ui.PathFillType.evenOdd
          : ui.PathFillType.nonZero;
    for (final command in source.commands) {
      switch (command) {
        case vg.MoveToCommand(:final x, :final y):
          path.moveTo(x, y);
        case vg.LineToCommand(:final x, :final y):
          path.lineTo(x, y);
        case vg.CubicToCommand(
          :final x1,
          :final y1,
          :final x2,
          :final y2,
          :final x3,
          :final y3,
        ):
          path.cubicTo(x1, y1, x2, y2, x3, y3);
        case vg.CloseCommand():
          path.close();
        default:
          break;
      }
    }
    return path;
  }
}

/// Reads SVG away from the screen's thread, latest first, and keeps the
/// drawings it read lately.
abstract final class _SvgReader {
  // Kept in the order they were last used.
  static final _cache = <String, _Drawing>{};
  static const _kept = 24;

  static _Drawing? cached(String xml) {
    final drawing = _cache.remove(xml);
    if (drawing != null) _cache[xml] = drawing;
    return drawing;
  }

  static Future<_Drawing?> read(String xml) async {
    final kept = cached(xml);
    if (kept != null) return kept;
    vg.VectorInstructions? instructions;
    try {
      instructions = xml.length < 3000
          ? _parse(xml)
          : await compute(_parse, xml);
    } catch (_) {
      instructions = null;
    }
    if (instructions == null ||
        instructions.width <= 0 ||
        instructions.height <= 0) {
      return null;
    }
    final drawing = _Drawing(instructions);
    _cache[xml] = drawing;
    while (_cache.length > _kept) {
      _cache.remove(_cache.keys.first);
    }
    return drawing;
  }

  static vg.VectorInstructions? _parse(String xml) {
    try {
      return vg.parseWithoutOptimizers(xml, key: 'assistant');
    } catch (_) {
      return null;
    }
  }
}

/// A drawing the assistant made. It follows the widget's values when they
/// change, and keeps the last drawing while the next one is read.
class WidgetSvg extends StatefulWidget {
  const WidgetSvg({
    super.key,
    required this.svg,
    required this.alt,
    required this.height,
    this.animate = true,
  });

  /// The SVG with the widget's values and the app's colors in it.
  final String svg;
  final String alt;
  final double height;
  final bool animate;

  @override
  State<WidgetSvg> createState() => _WidgetSvgState();
}

class _WidgetSvgState extends State<WidgetSvg> {
  _Drawing? _drawing;
  bool _failed = false;
  String? _reading;
  String? _next;

  @override
  void initState() {
    super.initState();
    _drawing = _SvgReader.cached(widget.svg);
    if (_drawing == null) _read(widget.svg);
  }

  @override
  void didUpdateWidget(WidgetSvg oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.svg == widget.svg) return;
    final kept = _SvgReader.cached(widget.svg);
    if (kept != null) {
      _drawing = kept;
      _failed = false;
      _next = null;
    } else {
      _read(widget.svg);
    }
  }

  void _read(String xml) {
    // One read at a time: while one runs, only the latest waits.
    if (_reading != null) {
      _next = xml;
      return;
    }
    _reading = xml;
    unawaited(
      _SvgReader.read(xml).then((drawing) {
        if (!mounted) return;
        _reading = null;
        final next = _next;
        _next = null;
        // Neither the latest nor on the way to it: the values went back to
        // ones drawn before, and that drawing shows already.
        if (next == null && xml != widget.svg) return;
        setState(() {
          if (drawing != null) {
            _drawing = drawing;
            _failed = false;
          } else if (_drawing == null) {
            _failed = true;
          }
        });
        if (next != null && next != xml) _read(next);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final drawing = _drawing;
    Widget child;
    if (drawing != null) {
      child = CustomPaint(
        key: const ValueKey('drawing'),
        size: Size.infinite,
        painter: _SvgPainter(drawing, colors.text),
      );
    } else if (_failed) {
      child = Container(
        key: const ValueKey('failed'),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.subtleFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          widget.alt,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.5, color: colors.secondary),
        ),
      );
    } else {
      child = const SizedBox.expand(key: ValueKey('waiting'));
    }
    return Semantics(
      image: true,
      label: widget.alt,
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedSwitcher(
          duration: widget.animate && !AssistantMotion.reduced(context)
              ? const Duration(milliseconds: 450)
              : Duration.zero,
          switchInCurve: AssistantMotion.arrive,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: .96, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          // Once it shows, a new drawing simply takes its place.
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [
              if (current?.key != const ValueKey('drawing')) ...previous,
              ?current,
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _SvgPainter extends CustomPainter {
  _SvgPainter(this.drawing, this.textColor);

  final _Drawing drawing;
  final Color textColor;

  ui.Paint? _fill(vg.Paint paint) {
    final fill = paint.fill;
    if (fill == null) return null;
    return ui.Paint()
      ..style = ui.PaintingStyle.fill
      ..isAntiAlias = true
      ..color = Color(fill.color.value)
      ..blendMode = ui.BlendMode.values[paint.blendMode.index]
      ..shader = _shader(fill.shader);
  }

  ui.Paint? _stroke(vg.Paint paint) {
    final stroke = paint.stroke;
    if (stroke == null) return null;
    return ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..isAntiAlias = true
      ..color = Color(stroke.color.value)
      ..blendMode = ui.BlendMode.values[paint.blendMode.index]
      ..strokeWidth = stroke.width ?? 1
      ..strokeCap = ui.StrokeCap.values[stroke.cap?.index ?? 0]
      ..strokeJoin = ui.StrokeJoin.values[stroke.join?.index ?? 0]
      ..strokeMiterLimit = stroke.miterLimit ?? 4
      ..shader = _shader(stroke.shader);
  }

  static ui.Shader? _shader(vg.Gradient? gradient) {
    final colors = gradient?.colors;
    final offsets = gradient?.offsets;
    if (gradient == null || colors == null || colors.isEmpty) return null;
    final list = [for (final color in colors) Color(color.value)];
    final stops = offsets != null && offsets.length == list.length
        ? offsets
        : null;
    final tile = ui.TileMode.values[gradient.tileMode?.index ?? 0];
    switch (gradient) {
      case vg.LinearGradient(:final from, :final to):
        return ui.Gradient.linear(
          Offset(from.x, from.y),
          Offset(to.x, to.y),
          list,
          stops,
          tile,
        );
      case vg.RadialGradient(
        :final center,
        :final radius,
        :final focalPoint,
        :final transform,
      ):
        return ui.Gradient.radial(
          Offset(center.x, center.y),
          radius,
          list,
          stops,
          tile,
          transform?.toMatrix4(),
          focalPoint == null ? null : Offset(focalPoint.x, focalPoint.y),
        );
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final instructions = drawing.instructions;
    final scale = math.min(
      size.width / instructions.width,
      size.height / instructions.height,
    );
    if (!scale.isFinite || scale <= 0) return;
    canvas.save();
    canvas.translate(
      (size.width - instructions.width * scale) / 2,
      (size.height - instructions.height * scale) / 2,
    );
    canvas.scale(scale);
    canvas.clipRect(
      Rect.fromLTWH(0, 0, instructions.width, instructions.height),
    );
    var depth = 0;
    double? textX;
    var textY = 0.0;
    Float64List? textTransform;
    for (final command in instructions.commands) {
      switch (command.type) {
        case vg.DrawCommandType.path:
          final path = drawing.paths.elementAtOrNull(command.objectId ?? -1);
          final paint = instructions.paints.elementAtOrNull(
            command.paintId ?? -1,
          );
          if (path == null || paint == null) continue;
          if (_fill(paint) case final fill?) canvas.drawPath(path, fill);
          if (_stroke(paint) case final stroke?) canvas.drawPath(path, stroke);
        case vg.DrawCommandType.saveLayer:
          final paint = instructions.paints.elementAtOrNull(
            command.paintId ?? -1,
          );
          canvas.saveLayer(
            null,
            (paint == null ? null : _fill(paint)) ?? ui.Paint(),
          );
          depth++;
        case vg.DrawCommandType.clip:
          final path = drawing.paths.elementAtOrNull(command.objectId ?? -1);
          canvas.save();
          depth++;
          if (path != null) canvas.clipPath(path);
        case vg.DrawCommandType.restore:
          if (depth > 0) {
            canvas.restore();
            depth--;
          }
        case vg.DrawCommandType.textPosition:
          final position = instructions.textPositions.elementAtOrNull(
            command.objectId ?? -1,
          );
          if (position == null) continue;
          if (position.reset) {
            textX = 0;
            textY = 0;
          }
          if (position.x != null) textX = position.x;
          if (position.y != null) textY = position.y!;
          if (position.dx != null) textX = (textX ?? 0) + position.dx!;
          if (position.dy != null) textY += position.dy!;
          textTransform = position.transform?.toMatrix4();
        case vg.DrawCommandType.text:
          final config = instructions.text.elementAtOrNull(
            command.objectId ?? -1,
          );
          final paint = instructions.paints.elementAtOrNull(
            command.paintId ?? -1,
          );
          if (config == null) continue;
          final x = textX ?? 0;
          var width = 0.0;
          for (final foreground in [
            if (paint == null) ui.Paint()..color = textColor,
            if (paint != null) ?_fill(paint),
            if (paint != null) ?_stroke(paint),
          ]) {
            final builder =
                ui.ParagraphBuilder(
                    ui.ParagraphStyle(textDirection: TextDirection.ltr),
                  )
                  ..pushStyle(
                    ui.TextStyle(
                      foreground: foreground,
                      fontSize: config.fontSize,
                      fontWeight: FontWeight.values[config.fontWeight.index],
                      fontFamily: 'Pretendard',
                      decoration: _decoration(config.decoration),
                      decorationColor: Color(config.decorationColor.value),
                    ),
                  )
                  ..addText(config.text);
            final paragraph = builder.build()
              ..layout(const ui.ParagraphConstraints(width: double.infinity));
            width = paragraph.maxIntrinsicWidth;
            if (textTransform != null) {
              canvas.save();
              canvas.transform(textTransform);
            }
            canvas.drawParagraph(
              paragraph,
              Offset(
                x - width * config.xAnchorMultiplier,
                textY - paragraph.alphabeticBaseline,
              ),
            );
            if (textTransform != null) canvas.restore();
            paragraph.dispose();
          }
          textX = x + width;
        case vg.DrawCommandType.vertices ||
            vg.DrawCommandType.mask ||
            vg.DrawCommandType.image ||
            vg.DrawCommandType.pattern:
          // The server lets none of these through.
          break;
      }
    }
    while (depth-- > 0) {
      canvas.restore();
    }
    canvas.restore();
  }

  static TextDecoration _decoration(vg.TextDecoration decoration) {
    final mask = decoration.mask;
    return TextDecoration.combine([
      if (mask & 0x1 != 0) TextDecoration.underline,
      if (mask & 0x2 != 0) TextDecoration.overline,
      if (mask & 0x4 != 0) TextDecoration.lineThrough,
    ]);
  }

  @override
  bool shouldRepaint(_SvgPainter oldDelegate) =>
      oldDelegate.drawing != drawing || oldDelegate.textColor != textColor;
}
