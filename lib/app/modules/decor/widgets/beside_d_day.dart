import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/developing_photo.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:flutter/material.dart';

/// What stands beside the day that is counted down to.
@immutable
sealed class BesideDDay {
  const BesideDDay();
}

/// A photo, also while the phone still looks at it.
class PhotoBeside extends BesideDDay {
  const PhotoBeside(this.image, {this.isAdding = false, this.picked});

  final ui.Image? image;
  final bool isAdding;

  /// The one that is looked at.
  final Uint8List? picked;
}

/// An item, as it would stand on that day.
class ItemBeside extends BesideDDay {
  const ItemBeside(this.item, this.pose, {this.lands = false});

  final DecorItem item;
  final ItemPose pose;

  /// Whether it was put there just now.
  final bool lands;
}

/// Shows it as large as there is room. Only a photo has corners.
class BesideDDayPicture extends StatelessWidget {
  const BesideDDayPicture(this.beside, {super.key, required this.radius});

  final BesideDDay beside;
  final double radius;

  @override
  Widget build(BuildContext context) => switch (beside) {
    PhotoBeside(:final image, :final isAdding, :final picked) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.expand(
        child: DevelopingPhoto(
          isLoading: isAdding,
          picked: picked,
          photo: image == null ? null : OwnImage(image, fit: BoxFit.cover),
        ),
      ),
    ),
    ItemBeside(:final item, :final pose, :final lands) => LayoutBuilder(
      builder: (context, room) {
        final shape = item.shape(pose);
        return Align(
          alignment: const Alignment(0, .7),
          child: ItemBounce(
            key: ValueKey(item.id),
            shape: shape,
            lands: lands,
            child: ItemPicture(
              item,
              pose: pose,
              unit: ItemPicture.unitFor(
                shape,
                width: room.maxWidth * .96,
                height: room.maxHeight * .92,
                most: 72,
              ),
            ),
          ),
        );
      },
    ),
  };
}
