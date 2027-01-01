import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:flutter/foundation.dart';

/// What a phone is looked over for.
enum WakePointKind {
  on('ON'),
  leave('LEAVE'),
  exact('EXACT'),
  notices('NOTICES'),
  overLock('OVERLOCK'),
  leftAlone('LEFTALONE'),
  list('LIST'),
  volume('VOLUME'),
  quiet('QUIET'),
  battery('BATTERY'),
  last('LAST');

  const WakePointKind(this.code);

  /// How another device of the account gets to know it.
  final String code;

  static WakePointKind? fromCode(String code) =>
      values.where((kind) => kind.code == code).firstOrNull;
}

/// What the button beside a point does about it.
enum WakeFix {
  turnOn('켜기'),
  handIn('다시 넣기'),
  tryOut('울려 보기'),
  exact('설정 열기', page: 'exact'),
  notices('설정 열기', page: 'notices'),
  overLock('설정 열기', page: 'overLock'),
  leftAlone('빼기', page: 'battery'),
  quiet('설정 열기', page: 'quiet'),
  volume('소리 키우기', page: 'volume');

  const WakeFix(this.label, {this.page});

  final String label;

  /// The page of the phone's settings it leads to.
  final String? page;
}

/// What keeps a phone that was asked to ring from doing so as it should.
enum WakeTrouble {
  /// iPhone: nobody has been asked for leave.
  unasked(
    '알람을 아직 허용하지 않았어요',
    '허용하면 근무표대로 울려요',
    brief: '알람 허용이 필요해요',
    line: '아직 허용하지 않아서 울리지 않아요',
    fix: WakeFix.turnOn,
  ),

  /// iPhone: somebody turned it off.
  silent(
    '지금은 알람이 울리지 않아요',
    '폰 설정에서 듀잇의 알람을 켜 주세요',
    brief: '알람 권한이 꺼졌어요',
    line: '알람 권한이 꺼져서 울리지 않아요',
    fix: WakeFix.exact,
  ),

  /// Android: it rings when the system finds the time.
  late(
    '알람이 늦게 울릴 수 있어요',
    '정확한 시각에 울리려면 허용이 필요해요',
    brief: '알람이 늦을 수 있어요',
    line: '알람이 제때 안 울릴 수 있어요',
    fix: WakeFix.exact,
  ),

  /// Android: it can be heard, and there is nothing to be seen.
  unseen(
    '알람 화면이 뜨지 않아요',
    '알림이 꺼져 있어서 소리만 나요',
    brief: '알람 화면이 안 떠요',
    line: '알림이 꺼져서 알람 화면이 안 떠요',
    fix: WakeFix.notices,
  );

  const WakeTrouble(
    this.title,
    this.note, {
    required this.brief,
    required this.line,
    required this.fix,
  });

  /// The worst of it, null where the phone does as it was asked to.
  static WakeTrouble? of(WakePhoneState phone, {required bool isIPhone}) =>
      switch (phone.isAllowed) {
        null => unasked,
        false => isIPhone ? silent : late,
        true => phone.notifies ? null : unseen,
      };

  /// Whether there is nothing to be heard at all.
  bool get isSilent => this == unasked || this == silent;

  final String title;
  final String note;

  /// In as few words as there is room for beside other things, and in one
  /// line of its own.
  final String brief;
  final String line;
  final WakeFix fix;
}

/// One thing a phone is looked over for, and what came of it.
@immutable
class WakePoint {
  const WakePoint(
    this.kind,
    this.title,
    this.note, {
    this.fix,
    this.isOpen = false,
    this.isOdd = false,
    this.level,
  });

  final WakePointKind kind;
  final String title;
  final String note;

  /// Whether it may keep the alarm from being heard.
  final bool isOpen;

  /// Null where a button is of no help, as with a low battery.
  final WakeFix? fix;

  /// Worth knowing, though there is nothing to be done about it any more.
  final bool isOdd;

  /// How much there is of it, for whoever says it in words of their own.
  final ({int value, int? max})? level;
}

/// What a phone tells of one thing it was looked over for: which one, whether
/// it is as it should be, and how much there is of it.
typedef WakeTold = ({String name, bool isOk, int? value, int? max});

/// Something that makes people wonder at night whether it still rings, and what
/// becomes of the alarm then.
typedef WakeCase = ({String when, String then, bool rings});

/// Whether this phone is going to ring as the roster says, in the words of the
/// phone itself. What it does not tell, such as how loud an iPhone rings, is
/// not taken for granted.
@immutable
class WakeCheck {
  const WakeCheck._(this.points, {this.others = 0});

  /// [rings] are the instants the roster comes to.
  factory WakeCheck.of(
    WakePhoneState phone, {
    required bool isOn,
    required Iterable<DateTime> rings,
    required List<WakeRecord> records,
    required DateTime now,
    required bool isIPhone,
  }) => WakeCheck._([
    if (!isOn)
      const WakePoint(
        WakePointKind.on,
        '이 폰에서 울리기',
        '아직 켜지 않았어요',
        isOpen: true,
        fix: WakeFix.turnOn,
      ),
    ..._leaves(phone, isOn: isOn, isIPhone: isIPhone),
    // Without leave the phone holds none, and that is what is to be said.
    if (isOn && phone.isAllowed == true) _list(phone, rings, now),
    ?_volume(phone, records, now, isIPhone: isIPhone),
    if (!isIPhone) _quiet(blocksAlarms: phone.blocksAlarms),
    ?_battery(phone),
    ?_last(records, now, isIPhone: isIPhone),
  ]);

  /// How another phone did when it was looked over. All it told the account of
  /// each [items] is whether that was as it should be, and how much there was
  /// of it. A list it was given before the last change [isUpToDate] no more.
  factory WakeCheck.told(
    Iterable<WakeTold> items, {
    required bool isIPhone,
    required bool isUpToDate,
  }) {
    final points = <WakePoint>[];
    var others = 0;
    for (final item in items) {
      final kind = WakePointKind.fromCode(item.name);
      if (kind == null) {
        if (!item.isOk) others += 1;
      } else if (kind != WakePointKind.list) {
        points.addAll([?_told(kind, item, isIPhone: isIPhone)]);
      } else if (isUpToDate) {
        points.add(item.isOk ? _listed : _missing);
      } else {
        points.add(_behind);
      }
    }
    return WakeCheck._(points, others: others);
  }

  final List<WakePoint> points;

  /// How many more things are to be done of which only a newer app can tell
  /// what they are.
  final int others;

  /// What is still to be done.
  List<WakePoint> get open => [
    for (final point in points)
      if (point.isOpen) point,
  ];

  /// What is as it should be, or cannot be helped.
  List<WakePoint> get settled => [
    for (final point in points)
      if (!point.isOpen) point,
  ];

  bool get isDone => open.isEmpty && others == 0;

  String get headline =>
      isDone ? '울릴 준비가 다 됐어요' : '${open.length + others}가지만 더 하면 돼요';

  static List<WakeCase> casesFor({required bool isIPhone}) => [
    if (isIPhone) ...const [
      (when: '무음 모드', then: _rings, rings: true),
      (when: '방해금지·집중 모드', then: _rings, rings: true),
      (when: '인터넷이 안 될 때', then: _rings, rings: true),
      (when: '앱을 밀어서 닫았을 때', then: _rings, rings: true),
      (when: '껐다 켰을 때', then: '잠금을 한 번 풀어 주세요', rings: true),
      // The system says so of any app with an alarm.
      (when: '앱을 가리거나 잠갔을 때', then: '울리지 않아요', rings: false),
    ] else ...const [
      (when: '무음·진동 모드', then: _rings, rings: true),
      (when: '방해금지', then: '알람까지 막지 않으면 $_rings', rings: true),
      (when: '인터넷이 안 될 때', then: _rings, rings: true),
      (when: '앱을 밀어서 닫았을 때', then: _rings, rings: true),
      (when: '껐다 켰을 때', then: '잠금을 풀기 전에도 $_rings', rings: true),
      (when: '앱을 강제 종료했을 때', then: '다시 열 때까지 안 울려요', rings: false),
    ],
    (when: '폰이 꺼져 있을 때', then: '울리지 않아요', rings: false),
  ];

  static const _rings = '울려요';

  /// How long the ear is taken for a witness. Whoever has alarms hears them
  /// far more often.
  static const _heardFor = Duration(days: 30);

  /// How far ahead the lists are held against each other. A phone takes only
  /// so many, and gives up those furthest off.
  static const _listedFor = Duration(days: 14);

  static Iterable<WakePoint> _leaves(
    WakePhoneState phone, {
    required bool isOn,
    required bool isIPhone,
  }) sync* {
    if (isIPhone) {
      switch (phone.isAllowed) {
        case true:
          yield _leave;
        case false:
          yield const WakePoint(
            WakePointKind.leave,
            '알람 권한',
            '꺼져 있어서 울리지 않아요',
            isOpen: true,
            fix: WakeFix.exact,
          );
        case null when isOn:
          yield const WakePoint(
            WakePointKind.leave,
            '알람 권한',
            '아직 허용하지 않았어요',
            isOpen: true,
            fix: WakeFix.turnOn,
          );
        case null:
        // It is asked for as soon as somebody turns the alarms on.
      }
      return;
    }
    final missing = [
      if (phone.isAllowed == false) _exact,
      if (!phone.notifies) _notices else if (!phone.isOverLock) _overLock,
      if (!phone.isLeftAlone) _leftAlone,
    ];
    if (missing.isEmpty) yield _leaveOfAll;
    yield* missing;
  }

  static const _leave = WakePoint(WakePointKind.leave, '알람 권한', '허용돼 있어요');
  static const _leaveOfAll = WakePoint(WakePointKind.leave, '권한', '모두 허용돼 있어요');
  static const _exact = WakePoint(
    WakePointKind.exact,
    '정확한 시각에 울리기',
    '꺼져 있어서 늦게 울릴 수 있어요',
    isOpen: true,
    fix: WakeFix.exact,
  );
  static const _notices = WakePoint(
    WakePointKind.notices,
    '알림 보내기',
    '꺼져 있어서 알람 화면이 안 떠요',
    isOpen: true,
    fix: WakeFix.notices,
  );
  static const _overLock = WakePoint(
    WakePointKind.overLock,
    '잠금 화면 위에 띄우기',
    '꺼져 있어서 작은 알림으로만 떠요',
    isOpen: true,
    fix: WakeFix.overLock,
  );
  static const _leftAlone = WakePoint(
    WakePointKind.leftAlone,
    '절전에서 빼기',
    '며칠 안 열면 폰이 듀잇을 재울 수 있어요',
    isOpen: true,
    fix: WakeFix.leftAlone,
  );

  static const _set = '폰에 넣어 둔 알람';
  static const _listed = WakePoint(WakePointKind.list, _set, '근무표와 같아요');
  static const _missing = WakePoint(
    WakePointKind.list,
    _set,
    '빠진 알람이 있어요',
    isOpen: true,
  );
  static const _behind = WakePoint(
    WakePointKind.list,
    _set,
    '바뀐 알람이 아직 안 들어갔어요',
    isOpen: true,
  );

  static WakePoint _list(
    WakePhoneState phone,
    Iterable<DateTime> rings,
    DateTime now,
  ) {
    final ahead = [
      for (final ring in rings)
        if (ring.isAfter(now)) ring,
    ]..sort();
    if (ahead.isEmpty) {
      return const WakePoint(WakePointKind.list, _set, '앞으로 울릴 알람이 없어요');
    }
    final last = now.add(_listedFor);
    final set = {for (final time in phone.set) time.millisecondsSinceEpoch};
    final missing = ahead
        .where((ring) => ring.isBefore(last))
        .where((ring) => !set.contains(ring.millisecondsSinceEpoch))
        .length;
    if (missing > 0) {
      return WakePoint(
        WakePointKind.list,
        _set,
        '$missing개가 빠져 있어요',
        isOpen: true,
        fix: WakeFix.handIn,
      );
    }
    return _listed;
  }

  static WakePoint? _volume(
    WakePhoneState phone,
    List<WakeRecord> records,
    DateTime now, {
    required bool isIPhone,
  }) {
    if (isIPhone) {
      final heard = records.where((record) => record.offAt != null).lastOrNull;
      final at = heard?.offAt;
      if (at == null || now.difference(at) > _heardFor) {
        return const WakePoint(
          WakePointKind.volume,
          _heard,
          '앱이 볼 수 없어서 들어 봐야 해요',
          isOpen: true,
          fix: WakeFix.tryOut,
        );
      }
      return WakePoint(
        WakePointKind.volume,
        _heard,
        '${_ago(at, now)} 귀로 확인했어요',
      );
    }
    final (volume, most) = (phone.volume, phone.maxVolume);
    return volume == null || most == null
        ? null
        : _loudness(volume, most, isLow: volume * 3 < most);
  }

  static const _heard = '벨소리 크기';

  static WakePoint _loudness(int volume, int most, {required bool isLow}) =>
      WakePoint(
        WakePointKind.volume,
        '알람 소리 크기',
        volume == 0
            ? '소리가 꺼져 있어요'
            : isLow
            ? '$most칸 가운데 $volume칸이라 작아요'
            : '$most칸 가운데 $volume칸',
        isOpen: isLow,
        fix: isLow ? WakeFix.volume : null,
        level: (value: volume, max: most),
      );

  static WakePoint _quiet({required bool blocksAlarms}) => blocksAlarms
      ? const WakePoint(
          WakePointKind.quiet,
          '방해금지',
          '알람까지 막고 있어요',
          isOpen: true,
          fix: WakeFix.quiet,
        )
      : const WakePoint(WakePointKind.quiet, '방해금지', '켜도 알람은 울려요');

  static WakePoint? _battery(WakePhoneState phone) => switch (phone.battery) {
    null => null,
    final battery => _charge(
      battery,
      isShort: battery < 20 && !phone.isCharging,
      isCharging: phone.isCharging,
    ),
  };

  static WakePoint _charge(
    int battery, {
    required bool isShort,
    bool isCharging = false,
  }) => WakePoint(
    WakePointKind.battery,
    '배터리',
    isShort
        ? '$battery%예요. 자기 전에 충전기에 꽂아 주세요'
        : '$battery%${isCharging ? ' · 충전 중' : ''}',
    isOpen: isShort,
    level: (value: battery, max: 100),
  );

  /// Null where the answer alone says nothing to anybody.
  static WakePoint? _told(
    WakePointKind kind,
    WakeTold told, {
    required bool isIPhone,
  }) {
    final (:name, :isOk, :value, :max) = told;
    return switch (kind) {
      WakePointKind.leave when isOk => isIPhone ? _leave : _leaveOfAll,
      // Refused, or never asked for: that phone does not tell which.
      WakePointKind.leave => const WakePoint(
        WakePointKind.leave,
        '알람 권한',
        '허용해야 울려요',
        isOpen: true,
      ),
      WakePointKind.exact when !isOk => _exact,
      WakePointKind.notices when !isOk => _notices,
      WakePointKind.overLock when !isOk => _overLock,
      WakePointKind.leftAlone when !isOk => _leftAlone,
      WakePointKind.volume when value != null && max != null => _loudness(
        value,
        max,
        isLow: !isOk,
      ),
      WakePointKind.volume => WakePoint(
        WakePointKind.volume,
        _heard,
        isOk ? '귀로 확인했어요' : '한 번 울려서 들어 봐야 해요',
        isOpen: !isOk,
      ),
      WakePointKind.quiet => _quiet(blocksAlarms: !isOk),
      WakePointKind.battery when value != null => _charge(
        value,
        isShort: !isOk,
      ),
      _ => null,
    };
  }

  /// What became of the last alarm of the roster.
  static WakePoint? _last(
    List<WakeRecord> records,
    DateTime now, {
    required bool isIPhone,
  }) {
    final last = records
        .where((record) => WakeCall.dutyOf(record.key) != null)
        .where((record) => record.at.isBefore(now))
        .lastOrNull;
    if (last == null) return null;
    WakePoint point(String words, {bool isOdd = false}) => WakePoint(
      WakePointKind.last,
      '지난 알람',
      '${_when(last.at)} $words',
      isOdd: isOdd,
    );

    final (rang, off) = (last.rangAt, last.offAt);
    if (rang == null && off == null) {
      return point('울리지 못했어요', isOdd: true);
    }
    // An iPhone rings by itself, and does not tell when.
    if (isIPhone) {
      return point(
        off == null ? '울렸어요' : '· ${DutyWords.clockOf(off.seoulWallTime)}에 껐어요',
      );
    }
    final late = rang?.difference(last.at).inMinutes ?? 0;
    return late < 1 ? point('제시각에 울렸어요') : point('$late분 늦게 울렸어요', isOdd: true);
  }

  /// `12/30 05:20`.
  static String _when(DateTime instant) {
    final time = instant.seoulWallTime;
    return '${DutyWords.shortDate(time)} ${DutyWords.clockOf(time)}';
  }

  static String _ago(DateTime at, DateTime now) {
    if (now.difference(at).inMinutes < 60) return '방금';
    final days = AppUtils.calendarDay(now.seoulWallTime)
        .difference(AppUtils.calendarDay(at.seoulWallTime))
        .inDays;
    return switch (days) {
      0 => '오늘',
      1 => '어제',
      _ => '$days일 전에',
    };
  }
}
