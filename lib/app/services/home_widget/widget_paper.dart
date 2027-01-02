import 'dart:ui';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';

/// How much of a scene's ground shows under the weeks of a month.
enum WidgetGround {
  /// All of it, the last week over its hills and roofs.
  whole(leaves: 46, least: 68, solid: 57, gone: 84),

  /// What 콩이 stands on, up to a little above the ears.
  strip(leaves: 20, least: 43, solid: 18.5, gone: 29);

  const WidgetGround({
    required this._leaves,
    required this._least,
    required this.solid,
    required this.gone,
  });

  /// So many of its dots the weeks leave free.
  final double _leaves;

  /// The lowest a week may get for it. Under any lower one, names would lose
  /// their letters.
  final double _least;

  /// From its foot on, it shows up to here, and until there no more.
  final double solid;
  final double gone;

  /// The picture is as wide as a phone's widget at two to the dot, and larger
  /// under a wider one.
  static double dotFor(double width) =>
      width <= 2 * PixelScene.width ? 2 : width / PixelScene.width;

  /// How high the weeks end above the edge of a widget [width] wide.
  double heightAt(double width) => _leaves * dotFor(width);

  /// What there is room for with [weeks] that begin [height] above the edge.
  static WidgetGround? under({
    required int weeks,
    required double width,
    required double height,
  }) => values
      .where(
        (ground) => (height - ground.heightAt(width)) / weeks >= ground._least,
      )
      .firstOrNull;
}

/// What the roster's widgets get of the paper somebody laid their calendar on:
/// how it looks each month, on a light phone and on a dark one.
///
/// They draw it themselves. Its pictures come with the app.
abstract final class WidgetPaper {
  static const version = 1;

  static Map<String, Object?> of(Decor? decor) {
    final looks = <(PaperLook, PaperLook)>[];
    final months = <int>[];
    for (var month = 1; month <= 12 && decor != null; month++) {
      PaperLook? on({required bool isDark}) =>
          PaperLook.of(decor, month: DateTime.utc(2026, month), isDark: isDark);
      final (light, dark) = (on(isDark: false), on(isDark: true));
      if (light == null || dark == null) break;
      if (!looks.contains((light, dark))) looks.add((light, dark));
      months.add(looks.indexOf((light, dark)));
    }
    return {
      'version': version,
      if (looks.isNotEmpty) ...{
        'months': months,
        'looks': [
          for (final (light, dark) in looks)
            {'light': _side(light), 'dark': _side(dark)},
        ],
      },
    };
  }

  static Map<String, Object?> _side(PaperLook look) {
    final inks = look.inks;
    return {
      'isNight': inks.isNight,
      ...switch (look.scene) {
        final scene? => _scene(scene, isNight: inks.isNight),
        null when look.goods != null => _bag(isNight: inks.isNight),
        null => _printed(look.paper!, isNight: inks.isNight),
      },
      'text': _rgb(inks.text),
      'muted': _rgb(inks.muted),
      'sunday': _rgb(inks.sunday),
      'saturday': _rgb(inks.saturday),
    };
  }

  static Map<String, Object?> _scene(
    PixelScene scene, {
    required bool isNight,
  }) {
    final SceneSky(:top, :low, :horizon) = scene.skyAt(isNight: isNight);
    return {
      'ground': [_rgb(top), _rgb(low), _rgb(horizon)],
      'picture': scene.stillGround(isNight: isNight),
      'underfoot': scene.underfoot,
    };
  }

  /// Nothing rolls on a home screen: a widget has the back of the bag alone.
  static Map<String, Object?> _bag({required bool isNight}) {
    final (:ground, :pattern) = StickerBag.groundAt(isNight: isNight);
    return {
      'ground': [_rgb(ground), _rgb(pattern)],
    };
  }

  /// The ground runs from its first color down to the last. The stars have
  /// colors of their own.
  static Map<String, Object?> _printed(
    PlainPaper paper, {
    required bool isNight,
  }) {
    final (:ground, :pattern) = paper.groundAt(isNight: isNight);
    return switch (paper) {
      PlainPaper.dusk => {
        'ground': [_rgb(ground), _rgb(pattern)],
      },
      PlainPaper.night => {
        'ground': [_rgb(ground), _rgb(PaperInks.nightSkyFoot)],
        'pattern': paper.code,
      },
      _ => {
        'ground': [_rgb(ground)],
        'pattern': paper.code,
        'ink': _rgb(pattern),
      },
    };
  }

  static int _rgb(Color color) => color.toARGB32() & 0xFFFFFF;
}
