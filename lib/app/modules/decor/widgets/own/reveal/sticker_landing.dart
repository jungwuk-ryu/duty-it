import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The place of a sticker in the cell it is chosen from. It stays empty while
/// the sticker is on its way there, and gives way a little as it arrives.
class StickerLanding extends StatefulWidget {
  const StickerLanding({
    super.key,
    required this.id,
    required this.shape,
    required this.child,
  });

  final String id;
  final DecorShape shape;
  final Widget child;

  /// The sticker that is on its way. Nothing else shows it meanwhile.
  static final expected = RxnString();

  static final _all = <_StickerLandingState>[];

  /// Where [id] can land now, on the page that is in front.
  static RenderBox? of(String id) {
    for (final each in _all.reversed) {
      if (each.widget.id != id) continue;
      if (!(ModalRoute.isCurrentOf(each.context) ?? true)) continue;
      final box = each.context.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return box;
    }
    return null;
  }

  @override
  State<StickerLanding> createState() => _StickerLandingState();
}

class _StickerLandingState extends State<StickerLanding> {
  final _bounce = GlobalKey<ItemBounceState>();
  late bool _isEmpty = StickerLanding.expected.value == widget.id;
  late final Worker _looking;

  @override
  void initState() {
    super.initState();
    StickerLanding._all.add(this);
    _looking = ever(StickerLanding.expected, (_) => _look());
  }

  @override
  void didUpdateWidget(StickerLanding old) {
    super.didUpdateWidget(old);
    _isEmpty = StickerLanding.expected.value == widget.id;
  }

  @override
  void dispose() {
    _looking.dispose();
    StickerLanding._all.remove(this);
    super.dispose();
  }

  void _look() {
    final isEmpty = StickerLanding.expected.value == widget.id;
    if (isEmpty == _isEmpty) return;
    setState(() => _isEmpty = isEmpty);
    if (!isEmpty) _bounce.currentState?.squish();
  }

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: _isEmpty ? 0 : 1,
    child: ItemBounce(key: _bounce, shape: widget.shape, child: widget.child),
  );
}
