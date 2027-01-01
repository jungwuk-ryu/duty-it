import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A sticker that is not kept yet, as large as fits a square of [side].
class NewItemPicture extends StatelessWidget {
  const NewItemPicture(this.picture, {super.key, required this.side});

  final OwnPicture picture;
  final double side;

  @override
  Widget build(BuildContext context) => ItemPicture(
    OwnItem(
      id: 'new',
      name: '',
      look: OwnLook.soft,
      image: '',
      madeAt: 0,
      picture: picture,
    ),
    pose: ItemPose.day,
    unit: ItemPicture.unitFor(
      picture.shape,
      width: side,
      height: side,
      most: side,
    ),
  );
}

/// Shows a sticker from close by on a mat, on which a white border is seen as
/// well as a dark one.
class StickerStage extends StatelessWidget {
  const StickerStage({super.key, required this.picture});

  /// Null while it is being made.
  final OwnPicture? picture;

  static const _height = 196.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CustomPaint(
        painter: _MatPainter(
          isNight: Theme.of(context).brightness == Brightness.dark,
        ),
        child: SizedBox(
          height: _height,
          child: Center(
            child: AnimatedSwitcher(
              duration: DuoMotion.durationOf(context),
              child: switch (picture) {
                null => const SizedBox.expand(),
                final picture => NewItemPicture(
                  key: ObjectKey(picture),
                  picture,
                  side: _height - 32,
                ),
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _MatPainter extends CustomPainter {
  const _MatPainter({required this.isNight});

  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isNight
              ? const [Color(0xFF2C3242), Color(0xFF1E222D)]
              : const [Color(0xFFDFE8F8), Color(0xFFD3DCF1)],
        ).createShader(box),
    );
    final dot = Paint()
      ..color = Colors.white.withValues(alpha: isNight ? .07 : .55);
    const step = 16.0;
    for (var y = (size.height % step + step) / 2; y < size.height; y += step) {
      for (var x = (size.width % step + step) / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_MatPainter oldDelegate) => oldDelegate.isNight != isNight;
}
