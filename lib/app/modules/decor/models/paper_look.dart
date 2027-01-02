import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// What a month lies on, and the colors everything on it takes from there.
@immutable
class PaperLook {
  const PaperLook._({this.paper, this.scene, this.goods, required this.inks});

  /// Null for a calendar on the plain page.
  static PaperLook? of(
    Decor decor, {
    required DateTime month,
    required bool isDark,
    DateTime? today,
  }) {
    if (decor.sceneOf(month) case final scene?) {
      return PaperLook._(
        scene: scene,
        inks: PaperInks.over(scene, isNight: decor.isNight(isDark: isDark)),
      );
    }
    if (decor.paper case final PlainPaper paper) {
      return PaperLook._(
        paper: paper,
        inks: PaperInks.on(paper, isNight: isDark),
      );
    }
    if (decor.bag case final bag?) {
      return PaperLook._(
        goods: decor.goodsOf(bag, today: today ?? DateTime.now()),
        inks: PaperInks.onBag(isNight: decor.isNight(isDark: isDark)),
      );
    }
    return null;
  }

  /// One of the three is there.
  final PlainPaper? paper;
  final PixelScene? scene;

  /// What is in a bag of stickers.
  final List<DecorItem>? goods;
  final PaperInks inks;

  /// Whether there is something at its foot worth keeping free.
  bool get hasGround => paper == null;

  static final _themes = Expando<ThemeData>();

  /// The app's own look, in the inks of the paper. The one of the night where
  /// the paper is dark, whatever the phone is set to.
  ThemeData get theme => _themes[inks] ??= () {
    final base = inks.isNight ? AppTheme.dark : AppTheme.light;
    final duty = inks.isNight ? DutyColors.dark : DutyColors.light;
    return base.copyWith(
      extensions: [
        base.extension<AppPalette>()!.copyWith(
          canvas: inks.ground,
          surface: inks.card,
          subtleSurface: inks.card,
          mutedSurface: inks.fill,
          border: inks.line,
          text: inks.text,
          secondaryText: inks.secondary,
          muted: inks.muted,
          disabled: inks.muted.withValues(alpha: .6),
          icon: inks.secondary,
          accent: inks.sunday,
          link: inks.saturday,
        ),
        duty.copyWith(
          sunday: inks.sunday,
          saturday: inks.saturday,
          outline: inks.outline,
        ),
      ],
      iconTheme: base.iconTheme.copyWith(color: inks.secondary),
      dividerColor: inks.line,
    );
  }();

  @override
  bool operator ==(Object other) =>
      other is PaperLook &&
      other.paper == paper &&
      other.scene == scene &&
      listEquals(other.goods, goods) &&
      identical(other.inks, inks);

  @override
  int get hashCode => Object.hash(paper, scene, goods?.length, inks);
}
