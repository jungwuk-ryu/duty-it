import 'dart:ui';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:flutter/foundation.dart';

/// The two colors of a paper: its ground, and what is drawn on it or what it
/// runs into.
typedef PaperGround = ({Color ground, Color pattern});

/// What the calendar lies on.
sealed class DecorPaper {
  /// As the account knows it.
  String get code;
  String get label;

  /// Null for none, and for one of a later version of the app.
  static DecorPaper? fromCode(Object? code) => _byCode[code];
  static final Map<String, DecorPaper> _byCode = {
    for (final paper in <DecorPaper>[
      ...PlainPaper.values,
      ...PixelScene.values,
      const SceneOfTheMonth(),
      ...StickerBag.values,
    ])
      paper.code: paper,
  };
}

enum PlainPaper implements DecorPaper {
  grid(
    '모눈',
    day: (ground: Color(0xFFFBFAF4), pattern: Color(0xFFDCE5F0)),
    night: (ground: Color(0xFF17191F), pattern: Color(0xFF272D39)),
  ),
  dot(
    '도트',
    day: (ground: Color(0xFFFAF7F0), pattern: Color(0xFFD2C9B8)),
    night: (ground: Color(0xFF18191D), pattern: Color(0xFF383C46)),
  ),
  line(
    '줄노트',
    day: (ground: Color(0xFFFCFBF7), pattern: Color(0xFFD6E1EF)),
    night: (ground: Color(0xFF16181D), pattern: Color(0xFF29303E)),
  ),
  kraft(
    '크라프트',
    day: (ground: Color(0xFFE8D5B7), pattern: Color(0xFFCDB287)),
    night: (ground: Color(0xFF362C22), pattern: Color(0xFF4D3F30)),
  ),

  /// Dark by day as well.
  night(
    '밤하늘',
    day: null,
    night: (ground: Color(0xFF131A36), pattern: Color(0xFFFFFFFF)),
  ),
  snow(
    '눈 오는 날',
    day: (ground: Color(0xFFEAF2FB), pattern: Color(0xFFFFFFFF)),
    night: (ground: Color(0xFF161E2A), pattern: Color(0xFF3C4C63)),
  ),
  dusk(
    '노을',
    day: (ground: Color(0xFFFCE8DE), pattern: Color(0xFFEEE2F5)),
    night: (ground: Color(0xFF2A1A20), pattern: Color(0xFF1F1B2D)),
  ),

  /// Only to write on: a calendar without a pattern has no paper.
  blank(
    '민무늬',
    day: (ground: Color(0xFFFFFFFF), pattern: Color(0xFFFBFAF8)),
    night: (ground: Color(0xFF2A2B30), pattern: Color(0xFF232428)),
  );

  const PlainPaper(this.label, {required this._day, required this._night});

  /// What a calendar can lie on.
  static final forCalendar = [
    for (final paper in values)
      if (paper != blank) paper,
  ];

  @override
  final String label;
  final PaperGround? _day;
  final PaperGround _night;

  @override
  String get code => name;

  bool get isAlwaysDark => _day == null;

  PaperGround groundAt({required bool isNight}) =>
      isNight ? _night : _day ?? _night;
}

/// The sky of a scene: its color at the top, further down, and right above
/// what stands on the ground.
@immutable
class SceneSky {
  const SceneSky(this.top, this.low, this.horizon);

  final Color top;
  final Color low;
  final Color horizon;
}

/// A landscape in pixels that moves, one for each month from January on. The
/// ground lies at the foot of the calendar; behind the days there is only sky.
///
/// Its pictures hold all frames in a grid. The first is whole, and each of the
/// rest has only what changed since the one before it.
enum PixelScene implements DecorPaper {
  spa(
    '겨울 온천',
    focus: .79,
    underfoot: 14,
    day: SceneSky(Color(0xFFC3DAF1), Color(0xFFE1EBF6), Color(0xFFCFDEEF)),
    night: SceneSky(Color(0xFF0A1030), Color(0xFF1A294F), Color(0xFF222E5A)),
  ),
  moon(
    '달 기지',
    focus: .44,
    underfoot: 17,
    frames: 80,
    columns: 10,
    day: SceneSky(Color(0xFFDCD8F8), Color(0xFFF6E5F1), Color(0xFFFFF3EC)),
    night: SceneSky(Color(0xFF0B0A24), Color(0xFF241E4D), Color(0xFF372A64)),
  ),
  han(
    '한강 첫차',
    focus: .41,
    underfoot: 12,
    frames: 80,
    columns: 10,
    day: SceneSky(Color(0xFFCFE2F6), Color(0xFFF1E5E5), Color(0xFFEDD6D0)),
    night: SceneSky(Color(0xFF101738), Color(0xFF2A2B57), Color(0xFF38335D)),
  ),
  bloom(
    '벚꽃 강가',
    focus: .15,
    underfoot: 5,
    day: SceneSky(Color(0xFFFCDCE6), Color(0xFFF2EAF3), Color(0xFFE4DCEC)),
    night: SceneSky(Color(0xFF4A3266), Color(0xFF2B2255), Color(0xFF342E63)),
  ),
  park(
    '놀이공원',
    focus: .79,
    underfoot: 11,
    frames: 80,
    columns: 10,
    still: 26,
    day: SceneSky(Color(0xFFBFE2FB), Color(0xFFE6F1F5), Color(0xFFF8EFE7)),
    night: SceneSky(Color(0xFF0F0D33), Color(0xFF291C54), Color(0xFF3E2867)),
  ),
  rain(
    '비 오는 거리',
    focus: .62,
    underfoot: 31,
    day: SceneSky(Color(0xFFD3DEF0), Color(0xFFDCE3ED), Color(0xFFCAD1D4)),
    night: SceneSky(Color(0xFF171736), Color(0xFF2D2B54), Color(0xFF3B3756)),
  ),
  reef(
    '바닷속',
    focus: .64,
    underfoot: 5,
    frames: 80,
    columns: 10,
    day: SceneSky(Color(0xFFE2F7F6), Color(0xFFB6E4EB), Color(0xFF9ED8E4)),
    night: SceneSky(Color(0xFF081330), Color(0xFF10294F), Color(0xFF13335D)),
  ),
  sea(
    '여름 바다',
    focus: .74,
    underfoot: 10,
    day: SceneSky(Color(0xFFBFE3F7), Color(0xFFE5F3F7), Color(0xFFFCF8EA)),
    night: SceneSky(Color(0xFF0D1430), Color(0xFF1C274E), Color(0xFF293862)),
  ),
  roof(
    '옥탑방 빨래',
    focus: .38,
    underfoot: 9,
    day: SceneSky(Color(0xFFB9E0F8), Color(0xFFDEEFF7), Color(0xFFD0DADE)),
    night: SceneSky(Color(0xFF0F1634), Color(0xFF222952), Color(0xFF32355C)),
  ),
  maple(
    '단풍 든 한옥',
    focus: .13,
    underfoot: 5,
    day: SceneSky(Color(0xFFFBD2B2), Color(0xFFEFE8E0), Color(0xFFEFD7C9)),
    night: SceneSky(Color(0xFF5A2C3A), Color(0xFF282346), Color(0xFF3F2F49)),
  ),
  camp(
    '호숫가 캠핑',
    focus: .36,
    underfoot: 6,
    day: SceneSky(Color(0xFFC4E2F4), Color(0xFFE5ECEC), Color(0xFFBFD1DD)),
    night: SceneSky(Color(0xFF0A1230), Color(0xFF1C2850), Color(0xFF1C294C)),
  ),
  snow(
    '눈 오는 마을',
    focus: .18,
    underfoot: 4,
    day: SceneSky(Color(0xFFCBDFF2), Color(0xFFE4EDF5), Color(0xFFD6E4F1)),
    night: SceneSky(Color(0xFF0E1530), Color(0xFF1C2749), Color(0xFF2A3760)),
  );

  const PixelScene(
    this.label, {
    required this.focus,
    required this.underfoot,
    required this._day,
    required this._night,
    this.frames = 64,
    this.columns = 8,
    this.still = 12,
  });

  /// In dots of the picture.
  static const width = 198;
  static const skyHeight = 336;
  static const groundHeight = 84;
  static const height = skyHeight + groundHeight;

  /// Eight a second, as often as the scenes were drawn for.
  static const frameTime = Duration(milliseconds: 125);

  static PixelScene of(int month) => values[month - 1];

  @override
  final String label;

  /// What to look at where only a part of it shows, from left to right.
  final double focus;

  /// So many dots at the foot of the ground lie under 콩이's feet, and can be
  /// left out where there is room for no more than 콩이.
  final int underfoot;
  final SceneSky _day;
  final SceneSky _night;
  final int frames;
  final int columns;

  /// The frame to show where nothing is to move.
  final int still;

  @override
  String get code => 'px$name';

  int get month => index + 1;

  SceneSky skyAt({required bool isNight}) => isNight ? _night : _day;

  String _picture(String part, bool isNight) =>
      'assets/decor/scenes/${name}_${isNight ? 'night' : 'day'}_$part.webp';

  String skyFrames({required bool isNight}) => _picture('sky', isNight);
  String groundFrames({required bool isNight}) => _picture('ground', isNight);

  /// The ground alone, not moving.
  String stillGround({required bool isNight}) => _picture('still', isNight);
}

/// A clear bag of stickers that roll around as the phone is held. Each of these
/// has other ones in it.
enum StickerBag implements DecorPaper {
  /// Those of one's own, of the season, and the usual ones.
  mixed(null),
  own(DecorPack.own),
  basic(DecorPack.basic),
  nursing(DecorPack.nursing),
  spring(DecorPack.spring),
  summer(DecorPack.summer),
  autumn(DecorPack.autumn),
  winter(DecorPack.winter);

  const StickerBag(this.pack);

  /// Null where they are of several.
  final DecorPack? pack;

  @override
  String get code => this == mixed ? 'bag' : 'bag$name';

  @override
  String get label => '스티커 팩';

  /// What is in it.
  String get goods => pack?.shortLabel ?? '골고루';

  static const _day = (ground: Color(0xFFF3F1FA), pattern: Color(0xFFD9E1F5));
  static const _night = (ground: Color(0xFF191B27), pattern: Color(0xFF232739));

  /// The back of the bag, from its top down.
  static PaperGround groundAt({required bool isNight}) =>
      isNight ? _night : _day;

  /// The film is milky where something is written on it: so much of its ground
  /// covers what lies behind.
  static const milk = .8;
}

/// Each month with its own scene.
class SceneOfTheMonth implements DecorPaper {
  const SceneOfTheMonth();

  @override
  String get code => 'pxall';

  @override
  String get label => '달마다 바꾸기';
}
