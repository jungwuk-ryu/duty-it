import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/diary/widgets/page_look.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The photo of a page over all the room there is, as soon as it is there.
class PagePhoto extends StatelessWidget {
  const PagePhoto(this.hash, {super.key});

  /// Beside the line about a page.
  static Widget tile(String hash) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox.square(dimension: IconTile.size, child: PagePhoto(hash)),
  );

  final String hash;

  @override
  Widget build(BuildContext context) {
    final photos = DiaryBook.current?.photos;
    final empty = ColoredBox(
      color: PageLook.of(context).noPhoto,
      child: const Center(
        child: Icon(Icons.image_outlined, size: 20, color: Color(0xB3FFFFFF)),
      ),
    );
    if (photos == null) return empty;
    return Obx(() {
      photos.revision.value;
      final photo = photos.find(hash);
      return AnimatedSwitcher(
        duration: DuoMotion.durationOf(context),
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: photo == null ? empty : OwnImage(photo, fit: BoxFit.cover),
      );
    });
  }
}
