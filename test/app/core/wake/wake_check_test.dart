import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nine in the evening of December 29, 2026 in Korea.
final _now = DateTime.utc(2026, 12, 29, 12);

/// Twenty past five on the mornings of the 30th and the 31st.
final _rings = [
  DateTime.utc(2026, 12, 29, 20, 20),
  DateTime.utc(2026, 12, 30, 20, 20),
];

WakePhoneState _android({
  bool isAllowed = true,
  bool notifies = true,
  bool isOverLock = true,
  bool isLeftAlone = true,
  bool blocksAlarms = false,
  int volume = 12,
  int battery = 62,
  bool isCharging = false,
  List<DateTime>? set,
}) => WakePhoneState(
  canRing: true,
  isAllowed: isAllowed,
  notifies: notifies,
  isOverLock: isOverLock,
  isLeftAlone: isLeftAlone,
  blocksAlarms: blocksAlarms,
  volume: volume,
  maxVolume: 15,
  battery: battery,
  isCharging: isCharging,
  set: set ?? _rings,
);

WakePhoneState _iPhone({
  bool? isAllowed = true,
  List<DateTime>? set,
  int battery = 62,
}) => WakePhoneState(
  canRing: true,
  isAllowed: isAllowed,
  battery: battery,
  set: set ?? _rings,
);

WakeCheck _check(
  WakePhoneState phone, {
  bool isOn = true,
  List<DateTime>? rings,
  List<WakeRecord> records = const [],
}) => WakeCheck.of(
  phone,
  isOn: isOn,
  rings: rings ?? _rings,
  records: records,
  now: _now,
  isIPhone: phone.maxVolume == null,
);

/// One of the roster, [late] minutes after five twenty on the 29th.
WakeRecord _record({
  String key = '2026-12-29:WAKE',
  DateTime? at,
  int? late = 0,
  DateTime? offAt,
}) {
  final time = at ?? DateTime.utc(2026, 12, 28, 20, 20);
  return WakeRecord(
    key: key,
    title: '데이 기상',
    at: time,
    rangAt: late == null ? null : time.add(Duration(minutes: late)),
    offAt: offAt,
  );
}

String _said(WakePoint point) =>
    [point.title, point.note, ?point.fix?.label].join(' / ');

void main() {
  List<String> open(WakeCheck check) => [
    for (final it in check.open) _said(it),
  ];
  List<String> settled(WakeCheck check) => [
    for (final it in check.settled) _said(it),
  ];

  test('has nothing left to do on a phone that will ring', () {
    final check = _check(_android(), records: [_record()]);
    expect(check.headline, '울릴 준비가 다 됐어요');
    expect(open(check), isEmpty);
    expect(settled(check), [
      '권한 / 모두 허용돼 있어요',
      '폰에 넣어 둔 알람 / 근무표와 같아요',
      '알람 소리 크기 / 15칸 가운데 12칸',
      '방해금지 / 켜도 알람은 울려요',
      '배터리 / 62%',
      '지난 알람 / 12/29 05:20 제시각에 울렸어요',
    ]);
  });

  test('names each leave an Android phone does not give', () {
    final check = _check(
      _android(isAllowed: false, isOverLock: false, isLeftAlone: false),
    );
    expect(check.headline, '3가지만 더 하면 돼요');
    expect(open(check), [
      '정확한 시각에 울리기 / 꺼져 있어서 늦게 울릴 수 있어요 / 설정 열기',
      '잠금 화면 위에 띄우기 / 꺼져 있어서 작은 알림으로만 떠요 / 설정 열기',
      '절전에서 빼기 / 며칠 안 열면 폰이 듀잇을 재울 수 있어요 / 빼기',
    ]);
    // What cannot be shown at all cannot be shown over the lock screen.
    expect(open(_check(_android(notifies: false, isOverLock: false))), [
      '알림 보내기 / 꺼져 있어서 알람 화면이 안 떠요 / 설정 열기',
    ]);
  });

  test('has an iPhone ask, or says where it was refused', () {
    expect(open(_check(_iPhone(isAllowed: false), records: [_heard(0)])), [
      '알람 권한 / 꺼져 있어서 울리지 않아요 / 설정 열기',
    ]);
    expect(open(_check(_iPhone(isAllowed: null), records: [_heard(0)])), [
      '알람 권한 / 아직 허용하지 않았어요 / 켜기',
    ]);
    // Before anybody turned it on there is one thing to do, not two.
    expect(
      open(_check(_iPhone(isAllowed: null), isOn: false, records: [_heard(0)])),
      ['이 폰에서 울리기 / 아직 켜지 않았어요 / 켜기'],
    );
  });

  test('holds what the phone has against the roster', () {
    final far = DateTime.utc(2027, 1, 20, 20, 20);
    // Others may ring as well, and those far off may still be on their way.
    expect(
      open(
        _check(
          _android(set: [_now.add(const Duration(seconds: 9)), ..._rings]),
          rings: [..._rings, far],
        ),
      ),
      isEmpty,
    );
    expect(open(_check(_android(set: [_rings.last]))), [
      '폰에 넣어 둔 알람 / 1개가 빠져 있어요 / 다시 넣기',
    ]);
    // One that rang an hour ago is not missing.
    final past = _now.subtract(const Duration(hours: 1));
    expect(open(_check(_android(), rings: [past, ..._rings])), isEmpty);
    expect(
      settled(_check(_android(set: []), rings: [])),
      contains('폰에 넣어 둔 알람 / 앞으로 울릴 알람이 없어요'),
    );
  });

  test('knows how loud an Android phone is, and asks who hears an iPhone', () {
    List<String> sound(int volume) => [
      for (final it in _check(_android(volume: volume)).points)
        if (it.kind == WakePointKind.volume) _said(it),
    ];
    expect(sound(0), ['알람 소리 크기 / 소리가 꺼져 있어요 / 소리 키우기']);
    expect(sound(4), ['알람 소리 크기 / 15칸 가운데 4칸이라 작아요 / 소리 키우기']);
    expect(sound(5), ['알람 소리 크기 / 15칸 가운데 5칸']);

    String heard(List<WakeRecord> records) => _said(
      _check(
        _iPhone(),
        records: records,
      ).points.singleWhere((it) => it.kind == WakePointKind.volume),
    );
    const never = '벨소리 크기 / 앱이 볼 수 없어서 들어 봐야 해요 / 울려 보기';
    expect(heard([]), never);
    expect(heard([_heard(0)]), '벨소리 크기 / 방금 귀로 확인했어요');
    // The day is Korea's: one in the morning there is the day before in
    // Greenwich.
    expect(heard([_heard(20 * 60)]), '벨소리 크기 / 오늘 귀로 확인했어요');
    expect(heard([_heard(22 * 60)]), '벨소리 크기 / 어제 귀로 확인했어요');
    expect(heard([_heard(5 * 24 * 60)]), '벨소리 크기 / 5일 전에 귀로 확인했어요');
    expect(heard([_heard(31 * 24 * 60)]), never);
    // One that rang without anybody turning it off was heard by nobody.
    expect(heard([_record()]), never);
  });

  test('says when the battery will not last or the phone keeps quiet', () {
    expect(open(_check(_android(battery: 12))), [
      '배터리 / 12%예요. 자기 전에 충전기에 꽂아 주세요',
    ]);
    expect(
      settled(_check(_android(battery: 12, isCharging: true))),
      contains('배터리 / 12% · 충전 중'),
    );
    expect(open(_check(_android(blocksAlarms: true))), [
      '방해금지 / 알람까지 막고 있어요 / 설정 열기',
    ]);
  });

  test('tells how the last alarm of the roster went', () {
    WakePoint last(WakePhoneState phone, List<WakeRecord> records) => _check(
      phone,
      records: records,
    ).points.singleWhere((it) => it.kind == WakePointKind.last);
    final late = last(_android(), [_record(late: 7)]);
    expect(late.note, '12/29 05:20 7분 늦게 울렸어요');
    expect(late.isOdd, isTrue);
    final never = last(_android(), [_record(late: null)]);
    expect(never.note, '12/29 05:20 울리지 못했어요');
    // There is nothing to be done about it any more.
    expect((never.isOdd, never.isOpen), (true, false));
    // One tried out is none of the roster.
    expect(
      last(_android(), [_record(), _heard(1)]).note,
      '12/29 05:20 제시각에 울렸어요',
    );
    // An iPhone does not tell when it rang.
    final off = DateTime.utc(2026, 12, 28, 20, 21);
    expect(
      last(_iPhone(), [_record(offAt: off)]).note,
      '12/29 05:20 · 05:21에 껐어요',
    );
    expect(last(_iPhone(), [_record()]).note, '12/29 05:20 울렸어요');
    expect(
      _check(_android()).points.map((it) => it.kind),
      isNot(contains(WakePointKind.last)),
    );
  });

  test('is told from afar by letters and digits alone', () {
    for (final kind in WakePointKind.values) {
      expect(kind.code, matches(RegExp(r'^[A-Za-z0-9]{1,32}$')));
    }
    expect({for (final it in WakePointKind.values) it.code}, hasLength(11));
  });

  group('of another phone', () {
    /// What the account hears of [check], put into words again.
    WakeCheck told(
      WakeCheck check, {
      required bool isIPhone,
      bool isUpToDate = true,
    }) => WakeCheck.told(
      [
        for (final it in check.points)
          (
            name: it.kind.code,
            isOk: !it.isOpen,
            value: it.level?.value,
            max: it.level?.max,
          ),
      ],
      isIPhone: isIPhone,
      isUpToDate: isUpToDate,
    );

    test('says what an Android phone says itself', () {
      for (final phone in [
        _android(),
        _android(isAllowed: false, isOverLock: false, isLeftAlone: false),
        _android(notifies: false),
        _android(blocksAlarms: true, battery: 12),
        for (final volume in [0, 4, 5]) _android(volume: volume),
      ]) {
        final here = _check(phone);
        final there = told(here, isIPhone: false);
        expect(there.headline, here.headline);
        expect(there.points.map(_said), here.points.map(_said));
      }
    });

    test('says no more of an iPhone than it told', () {
      final fine = told(
        _check(_iPhone(), records: [_heard(0), _record()]),
        isIPhone: true,
      );
      expect(fine.isDone, isTrue);
      // When it was heard, and what became of the last one, it keeps.
      expect(settled(fine), [
        '알람 권한 / 허용돼 있어요',
        '폰에 넣어 둔 알람 / 근무표와 같아요',
        '벨소리 크기 / 귀로 확인했어요',
        '배터리 / 62%',
      ]);
      for (final isAllowed in [false, null]) {
        final silent = _check(_iPhone(isAllowed: isAllowed));
        expect(open(told(silent, isIPhone: true)), [
          '알람 권한 / 허용해야 울려요',
          '벨소리 크기 / 한 번 울려서 들어 봐야 해요',
        ]);
      }
    });

    test('does not take a list for right that was handed in before', () {
      final check = _check(_android());
      expect(open(told(check, isIPhone: false, isUpToDate: false)), [
        '폰에 넣어 둔 알람 / 바뀐 알람이 아직 안 들어갔어요',
      ]);
      final missing = _check(_android(set: [_rings.last]));
      expect(open(told(missing, isIPhone: false)), ['폰에 넣어 둔 알람 / 빠진 알람이 있어요']);
    });

    test('counts what only a newer app has words for', () {
      WakeCheck of(List<(String, bool)> items) => WakeCheck.told(
        [
          for (final (name, isOk) in items)
            (name: name, isOk: isOk, value: null, max: null),
        ],
        isIPhone: true,
        isUpToDate: true,
      );
      final check = of([('LEAVE', true), ('FOCUS', false), ('WATCH', true)]);
      expect(check.points, hasLength(1));
      expect((check.others, check.isDone), (1, false));
      expect(check.headline, '1가지만 더 하면 돼요');
      expect(of([('LEAVE', true), ('WATCH', true)]).isDone, isTrue);
      expect(of([('LEAVE', false), ('FOCUS', false)]).headline, '2가지만 더 하면 돼요');
    });
  });

  test('knows how far a phone is from ringing', () {
    WakeStanding of(WakePhoneState phone, {bool isOn = true}) =>
        phone.standing(isOn: isOn);
    expect(of(_android()), WakeStanding.on);
    expect(of(_android(), isOn: false), WakeStanding.off);
    expect(of(_android(isAllowed: false)), WakeStanding.refused);
    expect(of(_android(notifies: false)), WakeStanding.refused);
    expect(of(_iPhone(isAllowed: null)), WakeStanding.refused);
    expect(
      of(const WakePhoneState(canRing: false, isAllowed: true)),
      WakeStanding.timesOnly,
    );
    expect(
      of(const WakePhoneState(canRing: true, isTablet: true, isAllowed: true)),
      WakeStanding.timesOnly,
    );
  });

  test('names the worst of what keeps it from ringing', () {
    WakeTrouble? of(WakePhoneState phone) =>
        WakeTrouble.of(phone, isIPhone: phone.maxVolume == null);
    expect(of(_iPhone()), isNull);
    expect(of(_iPhone(isAllowed: false)), WakeTrouble.silent);
    expect(of(_iPhone(isAllowed: null)), WakeTrouble.unasked);
    expect(of(_android()), isNull);
    expect(of(_android(notifies: false)), WakeTrouble.unseen);
    expect(of(_android(isAllowed: false, notifies: false)), WakeTrouble.late);
  });

  test('is the same state as long as the phone says the same', () {
    expect(_android(), _android());
    expect(_android().hashCode, _android().hashCode);
    expect(_android(volume: 3), isNot(_android()));
    expect(_android(set: []), isNot(_android()));
  });
}

/// One tried out and answered so many minutes ago.
WakeRecord _heard(int minutes) => _record(
  key: 'TEST',
  at: _now.subtract(Duration(minutes: minutes + 1)),
  offAt: _now.subtract(Duration(minutes: minutes)),
);
