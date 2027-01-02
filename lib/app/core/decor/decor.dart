import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:flutter/foundation.dart';

/// What somebody calls a month, above it.
@immutable
class MonthTitle {
  const MonthTitle(this.text, {this.pattern = TapePattern.check});

  static const maxText = 14;

  final String text;
  final TapePattern pattern;

  @override
  bool operator ==(Object other) =>
      other is MonthTitle && other.text == text && other.pattern == pattern;

  @override
  int get hashCode => Object.hash(text, pattern);
}

/// The day somebody counts down to.
@immutable
class DDay {
  const DDay({
    required this.date,
    this.name = '',
    this.image,
    this.picture,
    this.sticker,
  });

  static const maxName = 14;

  final DateTime date;
  final String name;

  /// The hash of the picture beside it.
  final String? image;

  /// Null until it is on this phone.
  final OwnPicture? picture;

  /// The item beside it, as the account knows that. There is none where there
  /// is a picture.
  final String? sticker;

  DDay copyWith({String? name}) => DDay(
    date: date,
    name: name ?? this.name,
    image: image,
    picture: picture,
    sticker: sticker,
  );

  /// The same day beside a picture or an item, or by itself.
  DDay beside({String? image, String? sticker}) => DDay(
    date: date,
    name: name,
    image: image,
    sticker: image == null ? sticker : null,
  );

  @override
  bool operator ==(Object other) =>
      other is DDay &&
      other.date == date &&
      other.name == name &&
      other.image == image &&
      other.picture == picture &&
      other.sticker == sticker;

  @override
  int get hashCode => Object.hash(date, name, image, picture, sticker);
}

/// A tape on the calendar, by the day it starts on.
typedef TapeAt = ({DateTime start, DecorTape tape});

/// Everything somebody put on their calendar. It is the same one whatever they
/// do: a nurse's stays with them, from their days as a student on.
@immutable
class Decor {
  const Decor({
    this.items = const {},
    this.own = const {},
    this.tapes = const {},
    this.titles = const {},
    this.paperCode,
    this.isAlwaysNight,
    this.dDay,
  });

  /// Reads the records, each kind by its keys. [pictureOf] finds the pictures
  /// they name.
  factory Decor.fromValues({
    required Map<String, Map<String, dynamic>> days,
    Map<String, Map<String, dynamic>> own = const {},
    OwnPicture? Function(String image) pictureOf = _noPicture,
    required Map<String, Map<String, dynamic>> months,
    required Map<String, dynamic>? settings,
    required Map<String, dynamic>? dDay,
  }) {
    final items = <DateTime, String>{};
    final tapes = <DateTime, DecorTape>{};
    for (final MapEntry(:key, :value) in days.entries) {
      final day = ServerValue.day(key);
      if (value['sticker'] case final String item) items[day] = item;
      if (value
          case {'tapePattern': final String pattern, 'tapeDays': final int days}
          when days > 0) {
        tapes[day] = DecorTape(
          patternCode: pattern,
          days: math.min(days, daysLeftInWeek(day)),
          text: value['tapeText'] as String? ?? '',
        );
      }
    }
    final ownItems = [
      for (final MapEntry(key: id, :value) in own.entries)
        ?OwnItem.fromValue(id, value, pictureOf: pictureOf),
    ]..sort(_inOrder);
    return Decor(
      items: items,
      own: {for (final item in ownItems) item.id: item},
      tapes: tapes,
      titles: {
        for (final MapEntry(:key, :value) in months.entries)
          if (value['title'] case final String title when title.isNotEmpty)
            ServerValue.month(key): MonthTitle(
              title,
              pattern:
                  TapePattern.fromCode(value['titlePattern']) ??
                  TapePattern.check,
            ),
      },
      paperCode: settings?['paper'] as String?,
      isAlwaysNight: switch (settings?['paperLight']) {
        _day => false,
        _night => true,
        _ => null,
      },
      dDay: switch (dDay) {
        {'date': final String date} => DDay(
          date: ServerValue.day(date),
          name: dDay['name'] as String? ?? '',
          image: dDay['image'] as String?,
          picture: switch (dDay['image']) {
            final String image => pictureOf(image),
            _ => null,
          },
          sticker: dDay['image'] == null ? dDay['sticker'] as String? : null,
        ),
        _ => null,
      },
    );
  }

  static OwnPicture? _noPicture(String image) => null;

  /// The same on every phone, also for two of one moment.
  static int _inOrder(OwnItem a, OwnItem b) => switch (b.madeAt - a.madeAt) {
    0 => a.id.compareTo(b.id),
    final later => later,
  };

  static const _day = 'day';
  static const _night = 'night';

  /// What stands on a day, by the id of the item. It may be of a later version
  /// of the app, or a deleted one of one's own.
  final Map<DateTime, String> items;

  /// What somebody made of photos, by its id: the newest first, until they put
  /// it in another order.
  final Map<String, OwnItem> own;

  /// By the day each starts on.
  final Map<DateTime, DecorTape> tapes;

  /// By the first day of each month.
  final Map<DateTime, MonthTitle> titles;

  /// As the account has it.
  final String? paperCode;

  /// Whether a scene is shown by night, or by day; null where it goes with the
  /// phone.
  final bool? isAlwaysNight;
  final DDay? dDay;

  /// The item the account knows as [id], unless nothing is known of it here.
  DecorItem? itemById(String? id) => DecorItem.byId(id) ?? own[id];

  /// What stands on [day].
  DecorItem? itemOn(DateTime day) => itemById(items[day]);

  List<DecorItem> itemsIn(DecorPack pack) =>
      pack == DecorPack.own ? [...own.values] : DecorItem.of(pack);

  DecorPaper? get paper => DecorPaper.fromCode(paperCode);

  bool isNight({required bool isDark}) => isAlwaysNight ?? isDark;

  /// The moving scene behind [month].
  PixelScene? sceneOf(DateTime month) => switch (paper) {
    final PixelScene scene => scene,
    SceneOfTheMonth() => PixelScene.of(month.month),
    _ => null,
  };

  /// Whether the foot of [month] shows what it lies on, free of anything else.
  bool hasGround(DateTime month) => sceneOf(month) != null || bag != null;

  /// The bag the calendar lies on. One for somebody's own stickers has the
  /// others in it while there are none.
  StickerBag? get bag => switch (paper) {
    StickerBag.own when !hasLooseOwn => StickerBag.mixed,
    final StickerBag bag => bag,
    _ => null,
  };

  /// Whether there is one of somebody's own to put in a bag.
  bool get hasLooseOwn => own.values.any((item) => item.picture != null);

  /// What [bag] has in it on [today], one of each. There may be room for more.
  List<DecorItem> goodsOf(StickerBag bag, {required DateTime today}) {
    final mine = [
      for (final item in own.values)
        if (item.picture != null) item,
    ];
    final pack = bag.pack;
    if (pack == DecorPack.own) return mine;
    if (pack != null) return DecorItem.of(pack);
    final season = DecorItem.of(DecorPack.seasonOf(today));
    final usual = DecorItem.of(DecorPack.basic);
    return [
      ...mine.take(_mostOwn),
      for (var i = 0; i < math.max(season.length, usual.length); i++) ...[
        ?season.elementAtOrNull(i),
        ?usual.elementAtOrNull(i),
      ],
    ];
  }

  /// Of somebody's own among the others.
  static const _mostOwn = 8;

  MonthTitle? titleOf(DateTime month) =>
      titles[DateTime.utc(month.year, month.month)];

  /// Whether anything is there that a plain calendar would not have. What was
  /// made and stands on no day is not to be seen.
  bool get isEmpty =>
      items.isEmpty &&
      tapes.isEmpty &&
      titles.isEmpty &&
      paper == null &&
      dDay?.image == null &&
      dDay?.sticker == null;

  // ---------- Tapes ----------

  /// How many days its week has from [day] on, that day included.
  static int daysLeftInWeek(DateTime day) => 7 - day.weekday % 7;

  /// The most days a tape could run from [day]: a tape stays in its week and
  /// in its month.
  static int longestFrom(DateTime day) =>
      math.min(daysLeftInWeek(day), DutyRoster.daysIn(day) - day.day + 1);

  static DateTime lastDayOf(TapeAt at) =>
      DutyRoster.dayAfter(at.start, at.tape.days - 1);

  /// The tape that runs over [day].
  TapeAt? tapeOver(DateTime day) {
    for (var back = 0; back < 7; back++) {
      final start = DutyRoster.dayAfter(day, -back);
      if (tapes[start] case final tape? when tape.days > back) {
        return (start: start, tape: tape);
      }
    }
    return null;
  }

  /// How far a tape could run from [day] before it meets another. The one that
  /// starts there does not count.
  int roomFrom(DateTime day) {
    final longest = longestFrom(day);
    for (var days = 1; days < longest; days++) {
      if (tapes.containsKey(DutyRoster.dayAfter(day, days))) return days;
    }
    return longest;
  }

  // ---------- As records ----------

  static Map<String, dynamic> tapeValue(DecorTape? tape) => {
    'tapePattern': tape?.patternCode,
    'tapeDays': tape?.days,
    'tapeText': tape == null || tape.text.isEmpty ? null : tape.text,
  };

  static Map<String, dynamic> titleValue(MonthTitle? title) => {
    'title': title?.text,
    'titlePattern': title?.pattern.name,
  };

  static String? lightValue(bool? isAlwaysNight) => switch (isAlwaysNight) {
    null => null,
    false => _day,
    true => _night,
  };

  static Map<String, dynamic> dDayValue(DDay dDay) => {
    'date': AppUtils.formatIsoDate(dDay.date),
    'name': dDay.name.isEmpty ? null : dDay.name,
    'image': dDay.image,
    'sticker': dDay.sticker,
  };

  @override
  bool operator ==(Object other) =>
      other is Decor &&
      other.paperCode == paperCode &&
      other.isAlwaysNight == isAlwaysNight &&
      other.dDay == dDay &&
      mapEquals(other.items, items) &&
      mapEquals(other.own, own) &&
      mapEquals(other.tapes, tapes) &&
      mapEquals(other.titles, titles);

  @override
  int get hashCode => Object.hash(
    paperCode,
    isAlwaysNight,
    dDay,
    items.length,
    own.length,
    tapes.length,
    titles.length,
  );
}
