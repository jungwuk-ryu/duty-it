import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// What the camera sees, with a frame to hold the code into.
class CodeCamera extends StatelessWidget {
  const CodeCamera({
    super.key,
    required this.view,
    required this.isOpen,
    required this.isFound,
    this.height = 228,
  });

  /// The part of the phone whose camera it is.
  final String view;
  final bool isOpen;
  final bool isFound;
  final double height;

  static const _right = Color(0xFF1FAF78);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF2E2925)),
            if (isOpen && defaultTargetPlatform == TargetPlatform.iOS)
              UiKitView(viewType: view),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 42,
                vertical: height * 26 / 228,
              ),
              child: CustomPaint(
                painter: _CornersPainter(
                  isFound ? const Color(0xFF54E0A6) : Colors.white,
                ),
              ),
            ),
            if (isFound)
              const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _right,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 64,
                    child: Icon(
                      Icons.check_rounded,
                      size: 38,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const length = 26.0;
    const radius = 14.0;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    final corner = Path()
      ..moveTo(0, length)
      ..lineTo(0, radius)
      ..arcToPoint(
        const Offset(radius, 0),
        radius: const Radius.circular(radius),
      )
      ..lineTo(length, 0);
    for (final (x, y) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
      canvas
        ..save()
        ..translate(x * size.width, y * size.height)
        ..scale(x == 0 ? 1 : -1, y == 0 ? 1 : -1)
        ..drawPath(corner, line)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_CornersPainter oldDelegate) => oldDelegate.color != color;
}
