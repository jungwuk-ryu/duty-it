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

  group('Letters as alike as D and O', () {
    /// One that is [apart] from [shape], a little on the way to [other].
    CaptureShape nearly(CaptureShape shape, CaptureShape other, double apart) {
      for (var part = .01; ; part += .01) {
        final next = CaptureShape(
          normalized(
            Float32List.fromList([
              for (final (i, value) in shape.values.indexed)
                value * (1 - part) + other.values[i] * part,
            ]),
          ),
          shape.aspect,
        );
        if (1 - next.likeness(shape) >= apart) return next;
      }
    }

    DrawnSign printed(CaptureShape shape) =>
        DrawnSign(writing(shape, kind: MarkKind.print, ink: null));
    final d = printed(n);
    final o = printed(nearly(n, e, .03));

    test('are remembered as two', () {
      expect(d.isSameAs(o), isTrue, reason: 'near enough to be mistaken');
      final known = const KnownSigns().learn([
        (d, const SignAnswer.duty('D')),
        (o, const SignAnswer.duty('O')),
      ]);
      expect(known.length, 2);
      final answers = known.answersFor([o, d], isUsable: anyDuty);
      expect([for (final own in answers) own!.answer.typeId], ['O', 'D']);
      expect(answers.every((own) => own!.isExact), isTrue);
      expect(answers.any((own) => own!.isDoubtful), isFalse);
    });

    test('are in doubt where only one of them is known', () {
      final known = const KnownSigns().learn([(d, const SignAnswer.duty('D'))]);
      final answers = known.answersFor([d, o], isUsable: anyDuty);
      expect(answers.first!.isDoubtful, isFalse);
      expect(answers.last!.isDoubtful, isTrue);
    });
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
