import 'dart:ui';

import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/utils/perceived_color.dart';
import 'package:flutter/foundation.dart';

/// The colors to write with on a paper. They are fitted to each paper, so that
/// everything on the calendar can be read on its ground and on the pattern
/// alike; the duties keep the colors they have everywhere.
@immutable
class PaperInks {
  const PaperInks._({
    required this.isNight,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.sunday,
    required this.saturday,
    required this.ground,
    required this.card,
  });

  factory PaperInks.on(PlainPaper paper, {required bool isNight}) =>
      _fitted[(paper, isNight)] ??= () {
        final dark = isNight || paper.isAlwaysDark;
        final (:ground, :pattern) = paper.groundAt(isNight: dark);
        return PaperInks._fit(
          isNight: dark,
          ground: ground,
          surfaces: [
            ground,
            // The stars are no more than dots; what counts is the end of the
            // sky they are in.
            paper == PlainPaper.night ? nightSkyFoot : pattern,
          ],
        );
      }();

  factory PaperInks.over(PixelScene scene, {required bool isNight}) =>
      _fitted[(scene, isNight)] ??= PaperInks._fit(
        isNight: isNight,
        ground: scene.skyAt(isNight: isNight).top,
        surfaces: isNight ? _worstOfNights : _worstOfDays,
      );

  /// On the milky film over stickers of any colour.
  factory PaperInks.onBag({required bool isNight}) =>
      _fitted[(StickerBag.mixed, isNight)] ??= () {
        final ground = StickerBag.groundAt(isNight: isNight).ground;
        // By night there is the light in the film on top of it.
        final (behind, covered) = isNight
            ? (const Color(0xFFFFFFFF), StickerBag.milk - .05)
            : (const Color(0xFF000000), StickerBag.milk);
        return PaperInks._fit(
          isNight: isNight,
          ground: ground,
          surfaces: [ground, Color.lerp(behind, ground, covered)!],
        );
      }();

  factory PaperInks._fit({
    required bool isNight,
    required Color ground,
    required List<Color> surfaces,
  }) {
    Color fit(int ink, double least) => surfaces.fold(
      Color(ink),
      (ink, surface) => PerceivedColor.legible(ink, on: surface, least: least),
    );
    return PaperInks._(
      isNight: isNight,
      text: fit(isNight ? 0xFFF3F4F7 : 0xFF15171C, textContrast),
      secondary: fit(isNight ? 0xFFC4C8D0 : 0xFF45413B, secondaryContrast),
      muted: fit(isNight ? 0xFFA3A8B2 : 0xFF5D5952, contrast),
      sunday: fit(isNight ? 0xFFFF8587 : 0xFFC7312F, contrast),
      saturday: fit(isNight ? 0xFF8DB2FF : 0xFF2D66CF, contrast),
      ground: ground,
      card: Color.lerp(ground, const Color(0xFFFFFFFF), isNight ? .07 : .72)!,
    );
  }

  static final _fitted = <(DecorPaper, bool), PaperInks>{};

  static const textContrast = 7.0;
  static const secondaryContrast = 6.0;
  static const contrast = 4.6;

  /// Where the sky of [PlainPaper.night] is lightest.
  static const nightSkyFoot = Color(0xFF1E2858);

  /// The scenes were drawn so that nothing behind the letters is darker than
  /// this by day, or lighter by night.
  static const _worstOfDays = [Color(0xFFCCCCCC), Color(0xFFC0C0C0)];
  static const _worstOfNights = [Color(0xFF484848), Color(0xFF565656)];

  final bool isNight;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color sunday;
  final Color saturday;
  final Color ground;

  /// What lies on the paper, such as a card.
  final Color card;

  Color get line => text.withValues(alpha: .1);
  Color get outline => text.withValues(alpha: .22);
  Color get fill => text.withValues(alpha: isNight ? .08 : .05);
}
