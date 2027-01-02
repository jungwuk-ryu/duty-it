import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:flutter/material.dart';

/// A photo on white paper, as it comes out of the camera, put up with a strip
/// of tape.
class PhotoPrint extends StatelessWidget {
  const PhotoPrint(
    this.photo, {
    super.key,
    required this.side,
    required this.tape,
    required this.isNight,
  });

  final ui.Image photo;

  /// Of the photo itself, which is square.
  final double side;
  final TapePattern tape;

  /// Whether it lies in the light of the night.
  final bool isNight;

  static const _edge = 10.0;
  static const _foot = 30.0;
  static const _tape = Size(74, 20);

  /// How far the tape reaches over the paper.
  static const _over = 9.0;

  @override
  Widget build(BuildContext context) {
    final print = Container(
      padding: const EdgeInsets.fromLTRB(_edge, _edge, _edge, _foot),
      decoration: const BoxDecoration(
        color: Color(0xFFFFFFFF),
        borderRadius: BorderRadius.all(Radius.circular(3)),
        boxShadow: [
          BoxShadow(color: Color(0x1F000000), blurRadius: 3, spreadRadius: -1),
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 22,
            spreadRadius: -8,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: OwnImage(photo, width: side, height: side, fit: BoxFit.cover),
      ),
    );
    return Padding(
      // Room for what reaches over as it is turned.
      padding: const EdgeInsets.fromLTRB(8, _over + 4, 8, 8),
      child: Transform.rotate(
        angle: -.03,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            isNight
                // White paper would glare in the dark.
                ? ColorFiltered(
                    colorFilter: const ColorFilter.mode(
                      Color(0xFFDEDEDE),
                      BlendMode.modulate,
                    ),
                    child: print,
                  )
                : print,
            Positioned(
              top: -_over,
              child: Transform.rotate(
                angle: .05,
                child: SizedBox(
                  width: _tape.width,
                  child: TapeStrip(
                    pattern: tape,
                    height: _tape.height,
                    isNight: isNight,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
