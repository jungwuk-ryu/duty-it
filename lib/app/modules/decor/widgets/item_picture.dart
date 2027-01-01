import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:flutter/material.dart';

/// An item as it stands on something, with its shadow on the ground.
class ItemPicture extends StatelessWidget {
  const ItemPicture(
    this.item, {
    super.key,
    required this.pose,
    required this.unit,
    this.isNight,
  });

  final DecorItem item;
  final ItemPose pose;

  /// How large one unit of its shape is.
  final double unit;

  /// Whether it stands in the light of the night. Follows the theme if not
  /// said.
  final bool? isNight;

  /// The largest unit at which [shape] still fits into a box.
  static double unitFor(
    DecorShape shape, {
    required double width,
    required double height,
    required double most,
  }) => [most, width / shape.width, height / shape.height].reduce(math.min);

  @override
  Widget build(BuildContext context) {
    final shape = item.shape(pose);
    final width = shape.width * unit;
    final height = shape.height * unit;
    final night = isNight ?? Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ShadowPainter(shape, isNight: night),
        child: switch (item) {
          final PackItem item => Image.asset(
            item.picture(pose, isNight: night),
            width: width,
            height: height,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
          OwnItem(:final picture?) => OwnImage(
            night ? picture.night : picture.day,
            width: width,
            height: height,
          ),
          OwnItem() => null,
        },
      ),
    );
  }
}

/// An item at the foot of the cell it is chosen from, as large as [room] lets
/// it be and never larger than [most].
class ItemInCell extends StatelessWidget {
  const ItemInCell(
    this.item, {
    super.key,
    this.pose = ItemPose.day,
    required this.room,
    this.most = usualMost,
    this.around,
  });

  static const usualMost = 23.0;

  final DecorItem item;
  final ItemPose pose;
  final Size room;
  final double most;

  /// Puts something around its picture, and nothing of the cell.
  final Widget Function(Widget picture)? around;

  Widget _picture(DecorItem item) => ItemPicture(
    item,
    pose: pose,
    unit: ItemPicture.unitFor(
      item.shape(pose),
      width: room.width,
      height: room.height,
      most: most,
    ),
  );

  @override
  Widget build(BuildContext context) => switch (item) {
    // Its picture is still on the way to this phone.
    OwnItem(picture: null) => Center(
      child: Icon(Icons.image_outlined, size: 22, color: context.colors.muted),
    ),
    final item => Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: around?.call(_picture(item)) ?? _picture(item),
      ),
    ),
  };
}

/// A picture somebody made of a photo. One of a few large pixels keeps them.
class OwnImage extends StatelessWidget {
  const OwnImage(
    this.image, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.fill,
  });

  final ui.Image image;
  final double? width;
  final double? height;
  final BoxFit fit;

  static const _largePixels = 64;

  @override
  Widget build(BuildContext context) => RawImage(
    image: image,
    width: width,
    height: height,
    fit: fit,
    filterQuality: image.width <= _largePixels && image.height <= _largePixels
        ? FilterQuality.none
        : FilterQuality.medium,
  );
}

/// A soft shadow around where it touches the ground.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.shape, {required this.isNight});

  final DecorShape shape;
  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: Offset(shape.footX * size.width, size.height - 1),
      width: shape.footWidth * 1.12 * size.width,
      height: 6,
    );
    final color = isNight ? const Color(0xFF040616) : const Color(0xFF222654);
    // A round gradient, pressed flat.
    canvas
      ..save()
      ..translate(rect.center.dx, rect.center.dy)
      ..scale(rect.width / 2, rect.height / 2)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: isNight ? .62 : .36),
              color.withValues(alpha: isNight ? .3 : .17),
              color.withValues(alpha: 0),
            ],
            stops: const [0, .58, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.isNight != isNight;
}

/// Lets an item land where it is put down, and squish when it is touched. It
/// gives way from its foot.
class ItemBounce extends StatefulWidget {
  const ItemBounce({
    super.key,
    required this.shape,
    this.lands = false,
    required this.child,
  });

  final DecorShape shape;

  /// Falls into its place as it appears.
  final bool lands;
  final Widget child;

  @override
  State<ItemBounce> createState() => ItemBounceState();
}

class ItemBounceState extends State<ItemBounce>
    with SingleTickerProviderStateMixin {
  late final _moving = AnimationController(vsync: this);
  Animation<double>? _x;
  Animation<double>? _y;
  Animation<double>? _lift;

  static Animatable<double> _through(List<(double, double)> points) =>
      TweenSequence([
        for (var i = 1; i < points.length; i++)
          TweenSequenceItem(
            tween: Tween(
              begin: points[i - 1].$2,
              end: points[i].$2,
            ).chain(CurveTween(curve: Curves.easeOut)),
            weight: points[i].$1 - points[i - 1].$1,
          ),
      ]);

  static final _landing = (
    x: _through([(0, .94), (46, 1.17), (66, .94), (84, 1.04), (100, 1)]),
    y: _through([(0, 1.06), (46, .78), (66, 1.08), (84, .96), (100, 1)]),
    lift: _through([(0, -24), (46, 0), (66, -3.5), (84, 0), (100, 0)]),
  );
  static final _squish = (
    x: _through([(0, 1), (26, 1.15), (52, .94), (76, 1.03), (100, 1)]),
    y: _through([(0, 1), (26, .8), (52, 1.08), (76, .97), (100, 1)]),
    lift: ConstantTween<double>(0),
  );

  @override
  void initState() {
    super.initState();
    if (widget.lands) {
      _play(_landing, const Duration(milliseconds: 620));
    }
  }

  void squish() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() => _play(_squish, const Duration(milliseconds: 500)));
  }

  void _play(
    ({Animatable<double> x, Animatable<double> y, Animatable<double> lift})
    motion,
    Duration duration,
  ) {
    _x = motion.x.animate(_moving);
    _y = motion.y.animate(_moving);
    _lift = motion.lift.animate(_moving);
    _moving
      ..duration = duration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _moving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (x, y, lift) = (_x, _y, _lift);
    if (x == null ||
        y == null ||
        lift == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _moving,
      builder: (context, child) => Transform(
        alignment: Alignment(widget.shape.footX * 2 - 1, 1),
        transform: Matrix4.translationValues(0, lift.value, 0)
          ..scaleByDouble(x.value, y.value, 1, 1),
        child: child,
      ),
      child: widget.child,
    );
  }
}
