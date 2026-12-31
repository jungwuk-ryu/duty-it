import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';

/// The light a code stands in for others to see it.
class CodeGround extends StatelessWidget {
  const CodeGround({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 24, 14, 18),
    this.hasRings = false,
  });

  final Widget child;
  final EdgeInsets padding;

  /// Whether rings go out from the middle of it.
  final bool hasRings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: RadialGradient(
          center: const Alignment(0, -.1),
          radius: .9,
          stops: const [0, .5, 1],
          colors: isDark
              ? const [Color(0xFF323C55), Color(0xFF212940), Color(0xFF171C2A)]
              : const [Colors.white, Color(0xFFE9F0FC), Color(0xFFD9E4F8)],
        ),
      ),
      child: CustomPaint(
        painter: hasRings
            ? _RingsPainter(
                isDark ? const Color(0xFF8FAAEB) : const Color(0xFF6E90DC),
              )
            : null,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .46);
    for (final (radius, strength) in const [
      (128.0, .34),
      (172.0, .24),
      (218.0, .14),
    ]) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: strength),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) => oldDelegate.color != color;
}

/// A QR code on a card of its own, with whose it is under it.
class CodeCard extends StatelessWidget {
  const CodeCard({
    super.key,
    required this.url,
    required this.label,
    required this.size,
    this.foot,
  });

  /// Null while there is none yet.
  final String? url;

  /// What a screen reader calls it.
  final String label;
  final double size;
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
          color: Color(0x33182650),
          blurRadius: 30,
          spreadRadius: -8,
          offset: Offset(0, 16),
        ),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (url case final url?)
          QrView(url, label: label, size: size, quiet: 0)
        else
          SizedBox.square(
            dimension: size,
            child: const Icon(
              Icons.qr_code_2_rounded,
              size: 72,
              color: AppColors.g03,
            ),
          ),
        ?foot,
      ],
    ),
  );
}
