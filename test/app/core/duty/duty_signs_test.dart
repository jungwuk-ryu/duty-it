import 'dart:convert';
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_readings.dart';

/// A letter drawn as rows of characters, where a space is empty.
CaptureShape shapeOf(List<String> rows) => CaptureShape.of(
  (x, y) => y < 0 || y >= rows.length || x < 0 || x >= rows[y].length
      ? 0
      : rows[y][x] == ' '
      ? 0
      : 1,
  0,
  0,
  rows.first.length,
  rows.length,
);

void main() {
  bool anyDuty(String _) => true;

  MarkLook writing(
    CaptureShape shape, {
    MarkKind kind = MarkKind.fill,
    CaptureColor color = const CaptureColor(250, 210, 110),
    CaptureColor? ink = const CaptureColor(80, 60, 0),
  }) => MarkLook(kind: kind, color: color, shape: shape, ink: ink);

  final n = shapeOf([
    '##    ##',
    '###   ##',
    '####  ##',
    '## ## ##',
    '##  ####',
    '##   ###',
    '##    ##',
  ]);
  final e = shapeOf([
    '#######',
    '##     ',
    '##     ',
    '###### ',
    '##     ',
    '##     ',
    '#######',
  ]);

  test('keeps what a mark stands for through being saved', () {
    final known = const KnownSigns().learn([
      (DrawnSign(writing(n)), const SignAnswer.duty('N')),
      (DrawnSign(writing(e)), const SignAnswer.duty('abcd1234')),
      (DrawnSign(lookOf('x')), const SignAnswer.none()),
      (const WrittenSign('나이트'), const SignAnswer.duty('N')),
    ]);
    final read = KnownSigns.fromValue(jsonDecode(jsonEncode(known.toValue())));
    expect(read.length, 4);
    SignAnswer? answerFor(DutySign sign) =>
        read.answerFor(sign, isUsable: anyDuty);
    expect(answerFor(DrawnSign(writing(n))), const SignAnswer.duty('N'));
    expect(answerFor(DrawnSign(writing(e))), const SignAnswer.duty('abcd1234'));
    expect(answerFor(DrawnSign(lookOf('x'))), const SignAnswer.none());
    expect(answerFor(DrawnSign(lookOf('z'))), isNull);
    expect(answerFor(const WrittenSign('나이트')), const SignAnswer.duty('N'));
    expect(answerFor(const WrittenSign('이브')), isNull);
  });

  test('tells marks apart by letter, by color and by how they are shown', () {
    final sign = DrawnSign(writing(n));
    expect(sign.isSameAs(DrawnSign(writing(e))), isFalse);
    expect(
      sign.isSameAs(
        DrawnSign(writing(n, color: const CaptureColor(110, 120, 220))),
      ),
      isFalse,
    );
    expect(
      sign.isSameAs(
        DrawnSign(writing(n, ink: const CaptureColor(255, 255, 255))),
      ),
      isFalse,
    );
    expect(
      sign.isSameAs(DrawnSign(writing(n, kind: MarkKind.writing, ink: null))),
      isFalse,
    );
    expect(
      sign.isSameAs(
        DrawnSign(writing(n, color: const CaptureColor(246, 212, 116))),
      ),
      isTrue,
      reason: 'a picture sent on changes its colors a little',
    );
    expect(sign.isSameAs(const WrittenSign('N')), isFalse);
    expect(const WrittenSign('day').isSameAs(const WrittenSign('Day')), isTrue);
  });

  test('takes the latest answer and forgets the oldest', () {
    var known = const KnownSigns().learn([
      (const WrittenSign('D'), const SignAnswer.duty('D')),
    ]);
    known = known.learn([(const WrittenSign('D'), const SignAnswer.duty('E'))]);
    expect(known.length, 1);
    expect(
      known.answerFor(const WrittenSign('D'), isUsable: anyDuty),
      const SignAnswer.duty('E'),
    );
    known = known.learn([
      for (var i = 0; i < KnownSigns.most; i++)
        (WrittenSign('$i'), const SignAnswer.none()),
    ]);
    expect(known.length, KnownSigns.most);
    expect(known.answerFor(const WrittenSign('D'), isUsable: anyDuty), isNull);
  });

  test('has no answer whose duty is gone', () {
    final known = const KnownSigns().learn([
      (const WrittenSign('M'), const SignAnswer.duty('abcd1234')),
      (const WrittenSign('운동'), const SignAnswer.none()),
    ]);
    expect(
      known.answerFor(const WrittenSign('M'), isUsable: (_) => false),
      isNull,
    );
    expect(
      known.answerFor(const WrittenSign('운동'), isUsable: (_) => false),
      const SignAnswer.none(),
    );
  });

  test('leaves out what makes no sense', () {
    final good = const KnownSigns()
        .learn([(DrawnSign(writing(n)), const SignAnswer.duty('N'))])
        .toValue()
        .single;
    expect(KnownSigns.fromValue(null).length, 0);
    expect(KnownSigns.fromValue('text').length, 0);
    expect(
      KnownSigns.fromValue([
        good,
        7,
        <String, dynamic>{},
        {...good, 'kind': 'other'},
        {
          ...good,
          'color': [1, 2],
        },
        {...good, 'shape': 'not base64!'},
        {...good, 'shape': base64Encode(Uint8List(3))},
      ]).length,
      1,
    );
  });
}
