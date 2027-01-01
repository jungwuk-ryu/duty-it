import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';

/// The ground a code stands on for others to see it.
class CodeGround extends StatelessWidget {
  const CodeGround({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 24, 14, 18),
    this.hasDuties = false,
  });

  final Widget child;
  final EdgeInsets padding;

  /// Whether a month of duties goes past behind it.
  final bool hasDuties;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      color: context.colors.mutedSurface,
    ),
    child: CustomPaint(
      painter: hasDuties ? _WeeksPainter(DutyColors.of(context)) : null,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Weeks as the calendar draws them, days alike in one capsule.
class _WeeksPainter extends CustomPainter {
  const _WeeksPainter(this.colors);

  final DutyColors colors;

  static const _weeks = <List<(DutyKind?, int)>>[
    [(DutyKind.off, 1), (DutyKind.day, 3), (null, 1), (DutyKind.evening, 2)],
    [(DutyKind.night, 2), (null, 3), (DutyKind.off, 2)],
    [(DutyKind.day, 1), (DutyKind.off, 1), (null, 3), (DutyKind.night, 2)],
    [(DutyKind.evening, 2), (null, 3), (DutyKind.day, 2)],
    [(DutyKind.off, 2), (null, 3), (DutyKind.evening, 1), (DutyKind.off, 1)],
  ];

  static const _step = 47.0;
  static const _height = 30.0;

  @override
  void paint(Canvas canvas, Size size) {
    final day = size.width / 7;
    for (final (week, runs) in _weeks.indexed) {
      var from = 0;
      for (final (kind, length) in runs) {
        if (kind != null) {
          final box = Rect.fromLTWH(
            from * day + 4,
            18 + week * _step,
            length * day - 8,
            _height,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(box, const Radius.circular(_height / 2)),
            Paint()
              // Quiet enough for the card to be what is looked at.
              ..color = const Color(0x80000000)
              ..shader = colors.toneOf(kind).fill.createShader(box),
          );
        }
        from += length;
      }
    }
  }

  @override
  bool shouldRepaint(_WeeksPainter oldDelegate) => oldDelegate.colors != colors;
}

/// A code on a card of its own, with whose it is under it.
class CodeCard extends StatelessWidget {
  const CodeCard({super.key, required this.child, this.foot});

  final Widget child;
  final Widget? foot;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(16, 16, 16, foot == null ? 16 : 0),
    decoration: BoxDecoration(
      // A code is dark on white in the dark theme as well.
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2B17191F),
          blurRadius: 30,
          spreadRadius: -8,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: Column(mainAxisSize: MainAxisSize.min, children: [child, ?foot]),
  );
}

/// A QR code for a [CodeCard], or the place of one that is not there yet.
class CardQr extends StatelessWidget {
  const CardQr(this.url, {super.key, required this.label, required this.size});

  final String? url;

  /// What a screen reader calls it.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => switch (url) {
    final url? => QrView(url, label: label, size: size, quiet: 0),
    null => SizedBox.square(
      dimension: size,
      child: const Icon(
        Icons.qr_code_2_rounded,
        size: 72,
        color: AppColors.g03,
      ),
    ),
  };
}

/// A few digits to be read out, as large as there is room for.
class CodeDigits extends StatelessWidget {
  const CodeDigits(this.code, {super.key, this.color, this.size = 58});

  /// Null while there are none yet.
  final String? code;

  /// Null for that of any text.
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: code == null ? '코드를 준비하고 있어요' : '코드 ${code!.split('').join(' ')}',
    excludeSemantics: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        code ?? '····',
        style: TextStyle(
          color: code == null
              ? context.colors.disabled
              : color ?? context.colors.text,
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: 5,
          fontFeatures: const [FontFeature.tabularFigures()],
          height: 1.15,
        ),
      ),
    ),
  );
}
