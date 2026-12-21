import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:flutter_test/flutter_test.dart';

/// The server's reference cases: the app must compute every widget the same
/// way the server validated it.
void main() {
  final document =
      jsonDecode(
            File(
              'test/fixtures/assistant/expression-cases.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final today = ExpressionDate.tryParse(document['today'] as String)!;
  final cases = (document['cases'] as List).cast<Map<String, dynamic>>();

  group('conformance with expression-cases.json', () {
    test('covers every kind of case', () {
      expect(cases.length, greaterThanOrEqualTo(60));
      expect(cases.any((c) => c.containsKey('canonical')), isTrue);
      expect(cases.any((c) => c.containsKey('identifiers')), isTrue);
      expect(cases.any((c) => c.containsKey('template')), isTrue);
      expect(cases.any((c) => c['error'] == true), isTrue);
    });

    for (final (index, entry) in cases.indexed) {
      final label = (entry['expr'] ?? entry['template']) as String;
      test('#$index ${label.length > 60 ? label.substring(0, 60) : label}', () {
        final env =
            (WidgetExpressions.normalize(entry['env']) as Map<String, Object?>?) ??
            const {};
        final error = entry['error'] == true;
        final template = entry['template'] as String?;
        if (template != null) {
          if (error) {
            expect(
              () => WidgetExpressions.parseTemplate(template),
              throwsA(isA<ExpressionException>()),
            );
            return;
          }
          final parts = WidgetExpressions.parseTemplate(template);
          expect(
            WidgetExpressions.interpolateParts(parts, env, today: today),
            entry['result'],
          );
          final reparsed = WidgetExpressions.parseTemplate(
            WidgetExpressions.formatTemplate(parts),
          );
          expect(
            WidgetExpressions.interpolateParts(reparsed, env, today: today),
            entry['result'],
          );
          return;
        }
        final source = entry['expr'] as String;
        if (error) {
          expect(
            () => WidgetExpressions.parse(source),
            throwsA(isA<ExpressionException>()),
          );
          return;
        }
        final expr = WidgetExpressions.parse(source);
        final formatted = WidgetExpressions.format(expr);
        expect(
          WidgetExpressions.format(WidgetExpressions.parse(formatted)),
          formatted,
          reason: 'the canonical form reads back the same',
        );
        if (entry.containsKey('canonical')) {
          expect(formatted, entry['canonical']);
        }
        if (entry.containsKey('identifiers')) {
          expect(
            WidgetExpressions.identifiers(expr),
            (entry['identifiers'] as List).cast<String>().toSet(),
          );
        }
        if (entry.containsKey('result')) {
          final expected = WidgetExpressions.normalize(entry['result']);
          final actual = WidgetExpressions.evaluate(expr, env, today: today);
          expect(
            WidgetExpressions.valueEquals(expected, actual),
            isTrue,
            reason: '$source → expected $expected, got $actual',
          );
          final again = WidgetExpressions.evaluate(
            WidgetExpressions.parse(formatted),
            env,
            today: today,
          );
          expect(
            WidgetExpressions.valueEquals(expected, again),
            isTrue,
            reason: 'canonical $formatted → $again',
          );
        }
      });
    }
  });

  group('syntax limits', () {
    Object? eval(String source) => WidgetExpressions.evaluate(
      WidgetExpressions.parse(source),
      const {},
      today: today,
    );

    test('nests at most 32 levels', () {
      expect(eval('${'(' * 31}1${')' * 31}'), 1.0);
      expect(
        () => WidgetExpressions.parse('${'(' * 32}1${')' * 32}'),
        throwsA(isA<ExpressionException>()),
      );
      expect(eval('${'!' * 31}true'), false);
      expect(
        () => WidgetExpressions.parse('${'!' * 32}true'),
        throwsA(isA<ExpressionException>()),
      );
      expect(
        () => WidgetExpressions.parse('${'[' * 40}${']' * 40}'),
        throwsA(isA<ExpressionException>()),
      );
    });

    test('takes up to 300 characters', () {
      final exact = '11${'+1' * 149}';
      expect(exact.length, 300);
      expect(eval(exact), 160.0);
      expect(
        () => WidgetExpressions.parse('$exact+1'),
        throwsA(isA<ExpressionException>()),
      );
    });

    test('points at the character that went wrong', () {
      void assign() => WidgetExpressions.parse('1 = 2');
      expect(
        assign,
        throwsA(
          isA<ExpressionException>().having((e) => e.position, 'position', 2),
        ),
      );
    });

    test('a template that does not parse is shown as written', () {
      expect(WidgetExpressions.interpolate('점수 {{ 1 +', const {}), '점수 {{ 1 +');
      expect(
        WidgetExpressions.interpolate('{{missing.x}}점', const {}, today: today),
        '점',
      );
    });

    test('decimal rounding matches the server', () {
      expect(eval('round(1.005, 2)'), 1.01);
      expect(eval('round(2.5)'), 3.0);
      expect(eval('round(-2.5)'), -3.0);
      expect(eval('fixed(1, 2)'), '1.00');
      expect(eval('pct(0.125, 1)'), '12.5%');
      expect(eval('format(1234567.891)'), '1,234,567.89');
      expect(eval('format(-0.001)'), '0');
      expect(eval('-7 % 3'), -1.0);
      expect(WidgetExpressions.stringify(1e20), '100000000000000000000');
      expect(WidgetExpressions.stringify(0.1 + 0.2), '0.30000000000000004');
    });

    test('today is the day in Seoul', () {
      expect(
        ExpressionDate.today(DateTime.utc(2026, 12, 20, 15, 30)).toString(),
        '2026-12-21',
      );
    });
  });
}
