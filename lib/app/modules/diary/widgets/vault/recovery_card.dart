import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The colors of the card with the recovery code.
class _CardLook {
  const _CardLook.day()
    : ground = const [Color(0xFFFFF4E9), Color(0xFFFFE2DA)],
      ink = const Color(0xFF3B1712),
      quiet = const Color(0xFF7A4438),
      cell = const Color(0xBDFFFFFF);

  const _CardLook.night()
    : ground = const [Color(0xFF3A2923), Color(0xFF33201F)],
      ink = const Color(0xFFFFE6DC),
      quiet = const Color(0xFFDDB1A4),
      cell = const Color(0x14FFFFFF);

  final List<Color> ground;
  final Color ink;
  final Color quiet;
  final Color cell;

  LinearGradient get fill => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: ground,
  );
}

const _title = '듀잇 일지 복구 코드';

String _madeOn(DateTime day) => '${day.year}년 ${day.month}월 ${day.day}일에 만들었어요';

/// The code that opens the diary when the password is forgotten, to be written
/// down or kept as a picture.
class RecoveryCard extends StatelessWidget {
  const RecoveryCard(this.code, {super.key, required this.madeOn});

  final String code;
  final DateTime madeOn;

  static const _lockUnit = 28.0;

  /// How far the lock on the card stands over its edge.
  static const _over = 22.0;

  @override
  Widget build(BuildContext context) {
    final look = Theme.of(context).brightness == Brightness.dark
        ? const _CardLook.night()
        : const _CardLook.day();
    final groups = RecoveryCode.groupsOf(code);
    final perRow = stacksForText(context) ? 2 : 3;
    return Padding(
      padding: const EdgeInsets.only(top: _over),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 17, 16, 16),
            decoration: BoxDecoration(
              gradient: look.fill,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  // Beside the lock.
                  padding: const EdgeInsets.only(right: 52),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title,
                        style: TextStyle(
                          color: look.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.2,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        AppUtils.keepWords(_madeOn(madeOn)),
                        semanticsLabel: _madeOn(madeOn),
                        style: TextStyle(
                          color: look.quiet,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Semantics(
                  // Letter by letter: it is no word.
                  label: groups
                      .map((group) => group.split('').join(' '))
                      .join(', '),
                  excludeSemantics: true,
                  child: Column(
                    spacing: 7,
                    children: [
                      for (var at = 0; at < groups.length; at += perRow)
                        Row(
                          spacing: 7,
                          children: [
                            for (final group in groups.skip(at).take(perRow))
                              Expanded(child: _Group(group, look: look)),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Positioned(
            right: 18,
            top: -_over,
            child: ItemPicture(
              DecorItem.lock,
              pose: ItemPose.day,
              unit: _lockUnit,
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.letters, {required this.look});

  final String letters;
  final _CardLook look;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    decoration: BoxDecoration(
      color: look.cell,
      borderRadius: BorderRadius.circular(13),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        letters,
        style: TextStyle(
          color: look.ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
          height: 1.3,
          // One below the other they are easier to compare.
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}

/// The same as a picture to keep among one's photos. It says what it is for,
/// since it may be years until somebody looks for it, and whose it is only by
/// being theirs.
abstract final class RecoveryPicture {
  static const _size = Size(1080, 1200);
  static const _side = 96.0;

  /// As a PNG.
  static Future<Uint8List> draw(String code, {required DateTime madeOn}) async {
    const look = _CardLook.day();
    final lock = await _lock();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final all = Offset.zero & _size;
    canvas.drawRect(all, Paint()..shader = look.fill.createShader(all));

    const shape = DecorItem.lock;
    final lockShape = shape.shape(ItemPose.day);
    const unit = 130.0;
    canvas.drawImageRect(
      lock,
      Offset.zero & Size(lock.width.toDouble(), lock.height.toDouble()),
      Rect.fromLTWH(
        _size.width - _side - lockShape.width * unit,
        88,
        lockShape.width * unit,
        lockShape.height * unit,
      ),
      Paint()..filterQuality = FilterQuality.high,
    );
    lock.dispose();

    var y = 128.0;
    void write(
      String text, {
      required double size,
      required FontWeight weight,
      required Color color,
      double width = 0,
      double gap = 0,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: _style(size, weight, color)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width == 0 ? _size.width - 2 * _side : width);
      painter.paint(canvas, Offset(_side, y));
      y += painter.height + gap;
      painter.dispose();
    }

    write(
      '듀잇 일지\n복구 코드',
      size: 76,
      weight: FontWeight.w800,
      color: look.ink,
      width: 660,
      gap: 14,
    );
    write(
      _madeOn(madeOn),
      size: 36,
      weight: FontWeight.w600,
      color: look.quiet,
      gap: 56,
    );

    const gap = 20.0;
    const height = 148.0;
    final width = (_size.width - 2 * _side - gap) / 2;
    final groups = RecoveryCode.groupsOf(code);
    for (final (index, group) in groups.indexed) {
      final cell = Rect.fromLTWH(
        _side + index % 2 * (width + gap),
        y + index ~/ 2 * (height + gap),
        width,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(cell, const Radius.circular(36)),
        Paint()..color = look.cell,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: group,
          style: _style(
            78,
            FontWeight.w800,
            look.ink,
          ).copyWith(letterSpacing: 8),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        cell.center - Offset(painter.width / 2 - 4, painter.height / 2),
      );
      painter.dispose();
    }
    y += (groups.length / 2).ceil() * (height + gap) + 40;

    write(
      '일지 비밀번호를 잊었을 때 ‘비밀번호를 잊었어요’를 누르고\n'
      '이 스물네 글자를 넣어요. 내 계정에서만 통해요.',
      size: 36,
      weight: FontWeight.w600,
      color: look.quiet,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _size.width.toInt(),
      _size.height.toInt(),
    );
    picture.dispose();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  static TextStyle _style(double size, FontWeight weight, Color color) =>
      TextStyle(
        fontFamily: FontFamily.pretendard,
        color: color,
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
      );

  static Future<ui.Image> _lock() async {
    final file = await rootBundle.load(
      DecorItem.lock.picture(ItemPose.day, isNight: false),
    );
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(file));
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}
