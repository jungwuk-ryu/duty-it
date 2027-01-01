import 'dart:ui' as ui;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_views.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_chart.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_quiz.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_renderer.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_svg.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_support.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

/// A server that is never reached in these tests.
class _NoBackend implements AssistantBackend {
  /// What widgets saved, the one thing these tests let through.
  final saved = <(int, String, Map<String, Object?>)>[];

  @override
  Future<RequestResult<int>> saveWidgetInputs(
    int turnId,
    String widgetId, {
    required Map<String, Object?> inputs,
    String? deviceId,
  }) async {
    saved.add((turnId, widgetId, inputs));
    return RequestSuccess(saved.length);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

WidgetDocument _document(Map<String, dynamic> json) =>
    WidgetDocument.read({'v': 1, ...json})!;

void main() {
  group('WidgetRuntime', () {
    test('works out computed values in order and after each change', () {
      final runtime = WidgetRuntime(
        _document({
          'state': {'rate': 100, 'hours': 2},
          'computed': {'total': 'volume * 2', 'volume': 'rate * hours'},
          'root': {'type': 'text', 'value': '{{total}}'},
        }),
      );
      expect(runtime.value('volume'), 200);
      expect(runtime.value('total'), 400);
      runtime.set('hours', 3);
      expect(runtime.value('total'), 600);
      expect(runtime.text('{{total}} mL'), '600 mL');
    });

    test('changes only the names its state has', () {
      final runtime = WidgetRuntime(
        _document({
          'state': {'a': 1},
          'computed': {'b': 'a + 1'},
          'root': {'type': 'divider'},
        }),
      );
      var changes = 0;
      runtime.addListener(() => changes++);
      runtime.set('b', 10);
      runtime.set('missing', 1);
      runtime.set('a', 1);
      expect(changes, 0);
      expect(runtime.value('b'), 2);
    });

    test('goes back to the start on reset, and says so to inputs', () {
      final runtime = WidgetRuntime(
        _document({
          'state': {'name': '처음'},
          'root': {'type': 'divider'},
        }),
      );
      runtime.set('name', '바뀜');
      expect(runtime.value('name'), '바뀜');
      runtime.reset();
      expect(runtime.value('name'), '처음');
      expect(runtime.resets, 1);
    });

    test('escapes what an expression gives, not the template', () {
      final runtime = WidgetRuntime(
        _document({
          'state': {'note': '**굵게**'},
          'root': {'type': 'divider'},
        }),
      );
      expect(
        runtime.text('**메모**: {{note}}', escape: escapeMarkdown),
        r'**메모**: \*\*굵게\*\*',
      );
    });

    test('reads visible and disabled rules, failing safe', () {
      final runtime = WidgetRuntime(
        _document({
          'state': {'agree': false},
          'root': {'type': 'divider'},
        }),
      );
      expect(runtime.visible({'type': 'text', 'visible': 'agree'}), isFalse);
      expect(runtime.visible({'type': 'text'}), isTrue);
      expect(runtime.holds('!agree', fallback: false), isTrue);
      expect(runtime.holds('agree +', fallback: false), isFalse);
      expect(runtime.evaluate('nope('), isNull);
    });

    test('gives each input a starting value the state lacks', () {
      final document = _document({
        'state': {'kept': 5},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'toggle', 'bind': 'agree', 'label': '동의'},
            {'type': 'slider', 'bind': 'kept', 'min': 1, 'max': 9},
            {'type': 'slider', 'bind': 'dose', 'min': 2, 'max': 9},
            {
              'type': 'tabs',
              'tabs': [
                {
                  'label': 'A',
                  'children': [
                    {'type': 'checklist', 'bind': 'done', 'items': []},
                  ],
                },
                {
                  'label': 'B',
                  'children': [
                    {
                      'type': 'choice',
                      'bind': 'pick',
                      'multiple': true,
                      'options': [],
                    },
                    {'type': 'choice', 'bind': 'one', 'options': []},
                    {'type': 'text_input', 'bind': 'memo', 'label': '메모'},
                  ],
                },
              ],
            },
          ],
        },
      });
      expect(document.state, {
        'kept': 5.0,
        'agree': false,
        'dose': 2.0,
        'done': <Object?>[],
        'pick': <Object?>[],
        'one': null,
        'memo': '',
      });
      final runtime = WidgetRuntime(document);
      runtime.set('one', 'x');
      expect(runtime.value('one'), 'x');
    });

    test('reads a widget of a later version as none', () {
      expect(
        WidgetDocument.read({
          'v': 2,
          'root': {'type': 'text'},
        }),
        isNull,
      );
      expect(WidgetDocument.read({'v': 1}), isNull);
    });
  });

  group('WidgetSupport', () {
    bool draws(Map<String, dynamic> json) =>
        WidgetSupport.draws(_document(json));

    test('knows every node the server lists', () {
      // As rules/assistant.md on the server lists them.
      expect(WidgetSupport.nodeTypes, {
        ...['column', 'row', 'card', 'section', 'grid', 'tabs', 'accordion'],
        ...['divider', 'spacer', 'text', 'markdown', 'badge', 'icon'],
        ...['key_value', 'list', 'table', 'stat', 'stat_grid', 'progress'],
        ...['timeline', 'callout', 'chart', 'countdown', 'svg', 'image'],
        ...['event_card', 'job_card', 'company_card', 'volunteer_card'],
        ...['entity_list', 'choice', 'toggle', 'slider', 'number_input'],
        ...['text_input', 'checklist', 'quiz', 'button'],
        ...['duty_month', 'days_off', 'duty_import'],
      });
    });

    test('draws a widget made only of what it knows', () {
      expect(
        draws({
          'state': {'rate': 60, 'on': false},
          'computed': {'drops': 'rate * 20'},
          'root': {
            'type': 'card',
            'children': [
              {'type': 'text', 'value': '분당 {{drops}}방울', 'visible': ''},
              {'type': 'progress', 'value': 'rate / 100'},
              {
                'type': 'chart',
                'kind': 'donut',
                'labels': ['a'],
                'series': [],
              },
              {
                'type': 'svg',
                'svg':
                    '<svg><rect width="{{rate &gt; 50 ? 50 : rate}}"/></svg>',
              },
              {
                'type': 'tabs',
                'tabs': [
                  {
                    'label': '첫 탭',
                    'children': [
                      {'type': 'toggle', 'bind': 'on', 'label': '켜기'},
                    ],
                  },
                ],
              },
              {
                'type': 'button',
                'label': '더하기',
                'disabled': 'rate >= 100',
                'action': [
                  {'type': 'set', 'key': 'rate', 'expr': 'rate + 10'},
                ],
              },
            ],
          },
        }),
        isTrue,
      );
    });

    test('leaves to the text a node it does not know, however deep', () {
      Map<String, dynamic> inside(Map<String, dynamic> node) => {
        'root': {
          'type': 'card',
          'children': [
            {
              'type': 'accordion',
              'items': [
                {
                  'title': '펼치기',
                  'children': [node],
                },
              ],
            },
          ],
        },
      };
      expect(draws(inside({'type': 'text', 'value': '안'})), isTrue);
      expect(draws(inside({'type': 'map', 'pins': []})), isFalse);
      expect(
        draws({
          'root': {'type': 'map'},
        }),
        isFalse,
      );
    });

    test('leaves to the text a chart of a kind it does not draw', () {
      expect(
        draws({
          'root': {
            'type': 'chart',
            'kind': 'radar',
            'labels': ['a'],
          },
        }),
        isFalse,
      );
    });

    test('leaves to the text an expression it cannot read', () {
      Map<String, dynamic> widget(Map<String, dynamic> node) => {
        'state': {'rate': 60},
        'root': {
          'type': 'column',
          'children': [node],
        },
      };
      // A function from a newer server, wherever it is.
      expect(
        draws(widget({'type': 'text', 'value': '{{pad(rate, 3)}} mL'})),
        isFalse,
      );
      expect(
        draws(
          widget({'type': 'text', 'value': '글', 'visible': 'pad(rate, 3)'}),
        ),
        isFalse,
      );
      expect(
        draws(widget({'type': 'progress', 'value': 'pad(rate)'})),
        isFalse,
      );
      expect(
        draws(
          widget({
            'type': 'svg',
            'svg': '<svg><text>{{pad(rate, 3)}}</text></svg>',
          }),
        ),
        isFalse,
      );
      expect(
        draws(
          widget({
            'type': 'button',
            'label': '바꾸기',
            'action': [
              {'type': 'set', 'key': 'rate', 'expr': 'pad(rate)'},
            ],
          }),
        ),
        isFalse,
      );
      expect(
        draws({
          'state': {'rate': 60},
          'computed': {'padded': 'pad(rate, 3)'},
          'root': {'type': 'text', 'value': '{{padded}}'},
        }),
        isFalse,
      );
    });
  });

  group('WidgetAction', () {
    test('reads them all in order, keeping those it does not know', () {
      final actions = WidgetAction.readAll([
        {'type': 'set', 'key': 'a', 'value': 1},
        {'type': 'teleport'},
        {'type': 'send', 'text': '계속'},
        {'type': 'reset'},
        {'type': 'copy', 'text': '하나 더'},
      ]);
      expect(actions.map((action) => action.runtimeType).toList(), [
        SetAction,
        UnknownAction,
        SendAction,
        ResetAction,
        CopyAction,
      ]);
      expect((actions[1] as UnknownAction).type, 'teleport');
      // One it knows that lacks what it needs is left out.
      expect(WidgetAction.readAll({'type': 'set'}), isEmpty);
    });

    test('reads a server action and whether it asks first', () {
      final action = WidgetAction.readAll({
        'type': 'server',
        'actionId': 'act-1',
        'kind': 'unbookmark',
        'target': 'job:3',
        'destructive': true,
      }).single;
      expect(action, isA<ServerAction>());
      action as ServerAction;
      expect(action.actionId, 'act-1');
      expect(action.destructive, isTrue);
    });
  });

  group('SvgTemplate', () {
    String fill(String svg, Map<String, String> values) =>
        SvgTemplate.fill(svg, (source) => values[source.trim()] ?? '');

    test('fills attributes and text, escaped for XML', () {
      expect(
        fill(
          '<svg viewBox="0 0 10 10"><rect width="{{w}}"/><text>{{t}}</text></svg>',
          {'w': '4', 't': 'a<b & c'},
        ),
        '<svg viewBox="0 0 10 10"><rect width="4"/><text>a&lt;b &amp; c</text></svg>',
      );
    });

    test('leaves out an attribute that would become a link', () {
      final out = fill(
        '<svg viewBox="0 0 10 10"><rect fill="{{c}}" width="2"/><rect fill="{{d}}"/><rect fill="{{e}}"/></svg>',
        {'c': 'url(https://x.test/a)', 'd': 'javascript:alert(1)', 'e': r'a\b'},
      );
      expect(
        out,
        '<svg viewBox="0 0 10 10"><rect width="2"/><rect/><rect/></svg>',
      );
    });

    test('reads an expression with its XML entities undone', () {
      final seen = <String>[];
      SvgTemplate.fill('<svg><text x="{{a &lt; b ? 1 : 2}}">t</text></svg>', (
        source,
      ) {
        seen.add(source);
        return '1';
      });
      expect(seen, ['a < b ? 1 : 2']);
    });

    test('keeps a quoted > inside a tag in the tag', () {
      expect(
        fill('<svg><text data-x="a>b" y="{{y}}">c</text></svg>', {'y': '3'}),
        '<svg><text data-x="a>b" y="3">c</text></svg>',
      );
    });
  });

  group('WidgetSvg', () {
    /// A square of [color]; one with many [parts] takes a while to read.
    String square(String color, {int parts = 0}) =>
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
        '${'<path d="M0 0L1 1"/>' * parts}'
        '<rect width="10" height="10" fill="$color"/></svg>';

    /// The color in the middle of the drawing under [key].
    Future<int> shown(WidgetTester tester, Key key) async {
      final color = await tester.runAsync(() async {
        final image = await tester
            .renderObject<RenderRepaintBoundary>(find.byKey(key))
            .toImage();
        final pixels = (await image.toByteData())!;
        final middle = image.width * (image.height ~/ 2) + image.width ~/ 2;
        image.dispose();
        return pixels.getUint32(middle * 4) >> 8;
      });
      return color!;
    }

    testWidgets('keeps the drawing its values went back to', (tester) async {
      const first = ValueKey('first');
      const second = ValueKey('second');
      final red = square('#ff0000');
      final green = square('#00ff00', parts: 300);
      Future<void> draw(Map<Key, String> drawings) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Column(
              children: [
                for (final MapEntry(:key, value: svg) in drawings.entries)
                  RepaintBoundary(
                    key: key,
                    child: WidgetSvg(
                      svg: svg,
                      alt: '그림',
                      height: 100,
                      animate: false,
                    ),
                  ),
              ],
            ),
          ),
        );
        await tester.pump();
      }

      await draw({first: red});
      expect(await shown(tester, first), 0xff0000);

      // On to one that is still being read, and back before it is. Another
      // reads the same one, to tell when it has been.
      await draw({first: green, second: green});
      await draw({first: red, second: green});
      var read = false;
      for (var i = 0; i < 100 && !read; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        read = await shown(tester, second) == 0x00ff00;
      }
      expect(read, isTrue);

      expect(await shown(tester, first), 0xff0000);
    });
  });

  group('QuizData', () {
    test('leaves out questions that cannot be answered', () {
      final quiz = QuizData.read({
        'type': 'quiz',
        'questions': [
          {
            'id': 'q1',
            'prompt': '정상 성인 맥박은 60~100회다',
            'choices': [
              {'label': 'O', 'value': true},
              {'label': 'X', 'value': false},
            ],
            'answer': true,
          },
          {
            'id': 'q2',
            'prompt': '선택지가 하나뿐',
            'choices': [
              {'label': '하나', 'value': 1},
            ],
            'answer': 1,
          },
        ],
      })!;
      expect(quiz.questions.single.trueFalse, isTrue);
      expect(quiz.questions.single.isRight(true), isTrue);
      expect(quiz.passRatio, .6);
    });

    test('matches a number answer however it was written', () {
      final quiz = QuizData.read({
        'questions': [
          {
            'prompt': '1 + 1',
            'choices': [
              {'label': '2', 'value': 2},
              {'label': '3', 'value': 3},
            ],
            'answer': 2.0,
          },
        ],
      })!;
      expect(quiz.questions.single.rightChoice?.label, '2');
    });
  });

  group('AssistantWidgetView', () {
    late _NoBackend backend;
    late AssistantChatController chat;
    late List<String> asked;
    late List<String> toasts;
    late List<BuildContext> kept;
    late List<DateTime> opened;
    late List<String> broughtIn;

    setUp(() {
      Get.testMode = true;
      backend = _NoBackend();
      chat = AssistantChatController(backend: backend);
      asked = [];
      toasts = [];
      kept = [];
      opened = [];
      broughtIn = [];
    });

    Future<void> pump(
      WidgetTester tester,
      Map<String, dynamic> widgetJson, {
      ChatTurn? turn,
      String fallback = '대신 보여 줄 글',
    }) async {
      final handlers = TurnHandlers(
        chat: chat,
        ask: asked.add,
        toast: (message, {action, onAction, done = false}) =>
            toasts.add(message),
        openMemory: () {},
        signIn: () {},
        openTab: (_) {},
        buildWidget: (context, turn, slot, part) => const SizedBox.shrink(),
        openLink: (_) {},
        openDay: opened.add,
        bringInDuties: broughtIn.add,
        keepInView: kept.add,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AssistantWidgetView(
                turn: turn ?? ChatTurn(clientMessageId: 'c1', userText: '질문'),
                slot: 0,
                part: WidgetPart(widgetJson, fallback),
                handlers: handlers,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
    }

    group('from the roster', () {
      final now = DateTime.now().toUtc().add(const Duration(hours: 9));
      DateTime dayFromNow(int days) =>
          DateTime.utc(now.year, now.month, now.day + days);
      String iso(DateTime day) =>
          ExpressionDate(day.year, day.month, day.day).toString();

      /// Days off from some days after the answer's day, with a night before
      /// and a day after.
      Map<String, dynamic> daysOff(int days, {int from = 1, int asked = 0}) {
        final first = dayFromNow(asked + from);
        DateTime day(int by) =>
            DateTime.utc(first.year, first.month, first.day + by);
        return {
          'v': 1,
          'id': 'w_off',
          'title': '$days일 쉬어요',
          'root': {
            'type': 'days_off',
            'from': iso(first),
            'to': iso(day(days - 1)),
            'days': days,
            'today': iso(dayFromNow(asked)),
            'strip': [
              {'date': iso(day(-1)), 'letter': 'N', 'kind': 'NIGHT'},
              for (var i = 0; i < days; i++)
                {'date': iso(day(i)), 'letter': '휴', 'kind': 'OFF'},
              {'date': iso(day(days)), 'letter': 'D', 'kind': 'DAY'},
            ],
          },
        };
      }

      Map<String, dynamic> month({
        String kind = 'night',
        String today = '2026-12-08',
        List<String> finished = const ['2026-12-01', '2026-12-02'],
        List<String> left = const ['2026-12-09', '2026-12-15'],
      }) => {
        'v': 1,
        'id': 'w_month',
        'title': '12월 나이트',
        'root': {
          'type': 'duty_month',
          'month': '2026-12',
          'kind': kind,
          'today': today,
          'finished': finished,
          'left': left,
        },
      };

      testWidgets('a month shows which are over and which are left', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, month());
        expect(findText('12월 나이트'), findsOneWidget);
        expect(findText('1–2, 9, 15일'), findsOneWidget);
        expect(find.text('31'), findsOneWidget);
        expect(find.text('32'), findsNothing);
        expect(find.text('끝난 나이트'), findsOneWidget);
        expect(find.text('남은 나이트'), findsOneWidget);
        expect(find.semantics.byLabel('끝난 나이트 1–2일, 남은 나이트 9, 15일'), findsOne);
        // The dates beside the title are said there.
        expect(find.semantics.byLabel('1–2, 9, 15일'), findsNothing);
        semantics.dispose();
      });

      testWidgets('a month without any left says nothing of them', (
        tester,
      ) async {
        await pump(tester, month(left: const []));
        expect(find.text('끝난 나이트'), findsOneWidget);
        expect(find.text('남은 나이트'), findsNothing);
      });

      testWidgets("today is marked only while it is the answer's day", (
        tester,
      ) async {
        final marked = find.byWidgetPredicate(
          (it) =>
              it is Container &&
              (it.decoration as BoxDecoration?)?.shape == BoxShape.circle,
        );
        final today = iso(dayFromNow(0));
        final json = month(today: today, finished: const [], left: [today]);
        (json['root'] as Map)['month'] = today.substring(0, 7);
        await pump(tester, json);
        expect(
          find.descendant(of: marked, matching: find.text('${now.day}')),
          findsOneWidget,
        );

        await pump(tester, month(today: '2020-12-08'));
        expect(marked, findsNothing);
      });

      testWidgets('a kind of duty this app does not know is told in words', (
        tester,
      ) async {
        await pump(tester, month(kind: 'twilight'));
        expect(find.text('31'), findsNothing);
        expect(
          findTextContaining('대신 보여 줄 글', findRichText: true),
          findsOneWidget,
        );
      });

      testWidgets('days off stand between the duties around them, a tap from '
          'the calendar', (tester) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, daysOff(3));
        expect(findText('3일 쉬어요'), findsOneWidget);
        expect(findText('내일부터'), findsOneWidget);
        expect(find.text('N'), findsOneWidget);
        expect(find.text('휴'), findsNWidgets(3));
        expect(find.text('D'), findsOneWidget);
        expect(
          find.semantics.byLabel(
            '${now.day}일 나이트, '
            '${DutyWords.span(dayFromNow(1), dayFromNow(3))} 쉬는 날, '
            '${dayFromNow(4).day}일 데이',
          ),
          findsOne,
        );
        semantics.dispose();

        await tester.tap(find.text('달력에서 보기'));
        expect(opened, [dayFromNow(1)]);
      });

      testWidgets('how long until days off is said on the day it was asked', (
        tester,
      ) async {
        await pump(tester, daysOff(3, from: 6));
        expect(findText('6일 뒤'), findsOneWidget);
        await pump(tester, daysOff(3, from: -1));
        expect(findText('지금'), findsOneWidget);

        await pump(tester, daysOff(3, from: 6, asked: -2));
        expect(findText('6일 뒤'), findsNothing);
        expect(
          findText(
            DutyWords.span(dayFromNow(4), dayFromNow(6), withMonth: true),
          ),
          findsOneWidget,
        );
      });

      testWidgets('many days off are cut short in the middle', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester, daysOff(7));
        expect(find.text('휴'), findsNWidgets(7));
        expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);

        await pump(tester, daysOff(12));
        expect(find.text('휴'), findsNWidgets(6));
        expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
        expect(find.text('${dayFromNow(12).day}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('without a roster it leads to bringing one in, for the '
          'same question', (tester) async {
        await pump(tester, {
          'v': 1,
          'id': 'w_import',
          'root': {'type': 'duty_import'},
        }, turn: ChatTurn(clientMessageId: 'c1', userText: '이번 달 나이트 며칠이야?'));
        expect(find.byType(AssistantCard), findsNothing);
        await tester.tap(find.text('근무표 넣기'));
        expect(broughtIn, ['이번 달 나이트 며칠이야?']);
      });
    });

    testWidgets('names the items its text names by ref', (tester) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_named',
        'root': {
          'type': 'column',
          'children': [
            {'type': 'volunteer_card', 'ref': 'volunteer:288'},
            {'type': 'markdown', 'value': '**volunteer:288** 는 기간이 길어요'},
          ],
        },
        'entities': {
          'volunteer:288': {'title': '심폐소생술 교육'},
        },
      });
      expect(
        findTextContaining('심폐소생술 교육 는 기간이 길어요', findRichText: true),
        findsOneWidget,
      );
      expect(
        findTextContaining('volunteer:288', findRichText: true),
        findsNothing,
      );
    });

    testWidgets('a countdown fits beside something else on a phone', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, {
        'v': 1,
        'id': 'w_left',
        'root': {
          'type': 'grid',
          'columns': 2,
          'children': [
            {'type': 'countdown', 'to': '2099-12-31T09:00', 'label': '마감까지'},
            {'type': 'text', 'value': '오른쪽'},
          ],
        },
      });
      expect(tester.takeException(), isNull);
      expect(find.text('시간'), findsOneWidget);
    });

    testWidgets("a slider's ends fit under it in the largest text", (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, {
        'v': 1,
        'id': 'w_rate',
        'state': {'rate': 60},
        'root': {
          'type': 'slider',
          'bind': 'rate',
          'min': 10,
          'max': 1000,
          'unit': ' mL/h',
        },
      });
      expect(tester.takeException(), isNull);
      final slider = tester.getRect(find.byType(Slider));
      expect(tester.getRect(find.text('10 mL/h')).left, slider.left);
      expect(tester.getRect(find.text('1000 mL/h')).right, slider.right);
    });

    testWidgets('a long value in a list goes under the title', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, dynamic> row(String trailing) => {
        'root': {
          'type': 'list',
          'items': [
            {
              'title': '서류 접수',
              'subtitle': '홈페이지',
              'trailing': trailing,
              'icon': 'calendar',
            },
          ],
        },
      };

      await pump(tester, row('D-7'));
      final title = tester.getRect(findText('서류 접수'));
      var trailing = tester.getRect(findText('D-7'));
      expect(trailing.left, greaterThan(title.right));

      await pump(tester, row('2026년 12월 31일 18:00까지'));
      trailing = tester.getRect(findText('2026년 12월 31일 18:00까지'));
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(findText('서류 접수')).height,
        title.height,
        reason: 'the title is not squeezed into a column',
      );
      expect(
        trailing.top,
        greaterThanOrEqualTo(tester.getRect(findText('홈페이지')).bottom),
      );
    });

    testWidgets('buttons, choices and numbers grow with larger text', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> show() => pump(tester, {
        'v': 1,
        'id': 'w_large',
        'state': {'shift': 'day'},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'button',
              'label': '계산',
              'action': {'type': 'share', 'text': '계산'},
            },
            {
              'type': 'choice',
              'bind': 'shift',
              'style': 'segmented',
              'options': [
                {'label': '낮', 'value': 'day'},
                {'label': '밤', 'value': 'night'},
              ],
            },
            {
              'type': 'tabs',
              'tabs': [
                {
                  'label': '앞',
                  'children': [
                    {'type': 'text', 'value': '앞쪽'},
                  ],
                },
                {
                  'label': '뒤',
                  'children': [
                    {'type': 'text', 'value': '뒤쪽'},
                  ],
                },
              ],
            },
            {
              'type': 'list',
              'ordered': true,
              'items': [
                {'title': '손 씻기'},
              ],
            },
            {
              'type': 'entity_list',
              'items': [
                {'ref': 'course:3'},
              ],
            },
          ],
        },
        'entities': {
          'course:3': {'kind': 'course', 'id': 3, 'title': '정맥주사 실무 과정'},
        },
      });
      await show();
      final sizes = {
        for (final label in ['계산', '낮', '앞', '1', '상세 페이지 열기'])
          label: tester.getSize(find.text(label)).height,
      };

      tester.platformDispatcher.textScaleFactorTestValue = 3.12;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show();
      expect(tester.takeException(), isNull);
      for (final label in sizes.keys) {
        expect(drawnWhole(tester, find.text(label)), isTrue, reason: label);
        expect(
          tester.getSize(find.text(label)).height,
          greaterThan(sizes[label]! * 3),
        );
      }
    });

    testWidgets('draws every kind of node without failing', (tester) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_all',
        'title': '모든 노드',
        'state': {'rate': 60, 'agree': false},
        'computed': {'drops': 'rate * 20'},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '분당 {{drops}}방울', 'style': 'title'},
            {'type': 'markdown', 'value': '**굵게** 와 [링크](https://dutyit.net)'},
            {'type': 'badge', 'label': '새 공고', 'tone': 'primary'},
            {'type': 'icon', 'name': 'hospital'},
            {
              'type': 'row',
              'children': [
                {'type': 'text', 'value': '왼쪽'},
                {'type': 'text', 'value': '오른쪽'},
              ],
            },
            {
              'type': 'card',
              'title': '카드',
              'children': [
                {
                  'type': 'key_value',
                  'items': [
                    {'label': '속도', 'value': '{{rate}} mL/h'},
                  ],
                },
              ],
            },
            {
              'type': 'section',
              'title': '목록',
              'children': [
                {
                  'type': 'list',
                  'ordered': true,
                  'items': [
                    {'title': '하나'},
                    {'title': '둘', 'subtitle': '설명'},
                  ],
                },
              ],
            },
            {
              'type': 'grid',
              'columns': 2,
              'children': [
                {'type': 'stat', 'label': '방울', 'value': '{{drops}}'},
                {'type': 'stat', 'label': '속도', 'value': '{{rate}}'},
              ],
            },
            {
              'type': 'stat_grid',
              'items': [
                {'label': 'A', 'value': '1'},
                {'label': 'B', 'value': '2'},
                {'label': 'C', 'value': '3'},
              ],
            },
            {
              'type': 'table',
              'columns': [
                {'key': 'name', 'label': '이름'},
                {'key': 'pay', 'label': '연봉', 'align': 'end'},
              ],
              'rows': [
                {'name': 'A병원', 'pay': 3200},
                {
                  'name': 'B병원',
                  'pay': {'text': '3,400', 'tone': 'success', 'bold': true},
                },
              ],
              'highlightRow': 1,
              'caption': '단위: 만 원',
            },
            {'type': 'progress', 'value': 'rate / 100', 'label': '진행'},
            {
              'type': 'timeline',
              'items': [
                {'date': '2026-01-02', 'title': '지원'},
                {'date': '2099-01-02T09:00', 'title': '면접'},
              ],
            },
            {
              'type': 'callout',
              'tone': 'tip',
              'title': '팁',
              'text': '{{rate}} 이상이면 확인',
            },
            {
              'type': 'chart',
              'kind': 'bar',
              'labels': ['1월', '2월'],
              'series': [
                {
                  'name': '공고',
                  'values': [3, 5],
                },
              ],
            },
            {'type': 'countdown', 'to': '2099-12-31T09:00', 'label': '마감까지'},
            {'type': 'countdown', 'to': '2099-12-31', 'label': '시험까지'},
            {
              'type': 'svg',
              'svg': '<svg viewBox="0 0 100 40"><rect width="{{rate}}" height="20" fill="@primary"/><text x="4" y="34">{{rate}}</text></svg>',
              'alt': '막대',
              'height': 80,
            },
            {
              'type': 'tabs',
              'tabs': [
                {
                  'label': '첫째',
                  'children': [
                    {'type': 'text', 'value': '첫 탭'},
                  ],
                },
                {
                  'label': '둘째',
                  'children': [
                    {'type': 'text', 'value': '둘째 탭'},
                  ],
                },
              ],
            },
            {
              'type': 'accordion',
              'expanded': 0,
              'items': [
                {
                  'title': '열린 칸',
                  'children': [
                    {'type': 'text', 'value': '안의 글'},
                  ],
                },
              ],
            },
            {'type': 'divider'},
            {'type': 'spacer', 'size': 'sm'},
            {
              'type': 'choice',
              'bind': 'pick',
              'label': '고르기',
              'options': [
                {'label': '가', 'value': 'a'},
                {'label': '나', 'value': 'b'},
              ],
            },
            {'type': 'toggle', 'bind': 'agree', 'label': '동의'},
            {
              'type': 'slider',
              'bind': 'rate',
              'min': 0,
              'max': 200,
              'step': 10,
              'unit': 'mL',
            },
            {
              'type': 'number_input',
              'bind': 'hours',
              'label': '시간',
              'min': 1,
              'max': 24,
            },
            {
              'type': 'text_input',
              'bind': 'memo',
              'label': '메모',
              'placeholder': '적어 주세요',
            },
            {
              'type': 'checklist',
              'bind': 'done',
              'items': [
                {'id': 'c1', 'label': '서류'},
                {'id': 'c2', 'label': '면접', 'description': '복장 확인'},
              ],
            },
            {
              'type': 'quiz',
              'questions': [
                {
                  'id': 'q1',
                  'prompt': '맞을까요?',
                  'choices': [
                    {'label': 'O', 'value': true},
                    {'label': 'X', 'value': false},
                  ],
                  'answer': true,
                },
              ],
            },
            {
              'type': 'button',
              'label': '다시',
              'style': 'secondary',
              'action': {'type': 'reset'},
            },
          ],
        },
      });
      expect(tester.takeException(), isNull);
      expect(findText('모든 노드'), findsOneWidget);
      expect(findText('분당 1200방울'), findsOneWidget);
      expect(findText('60 mL/h'), findsOneWidget);
      expect(findText('D-Day'), findsNothing);
      expect(findText('첫 탭'), findsOneWidget);
      expect(findText('안의 글'), findsOneWidget);
    });

    testWidgets('follows its state: a button sets, visible opens, send asks', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_flow',
        'state': {'count': 1},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '{{count}}잔'},
            {'type': 'text', 'value': '많이 마셨어요', 'visible': 'count >= 3'},
            {
              'type': 'button',
              'label': '한 잔 더',
              'action': {'type': 'set', 'key': 'count', 'expr': 'count + 1'},
            },
            {
              'type': 'button',
              'label': '물어보기',
              'action': {'type': 'send', 'text': '{{count}}잔이면 괜찮아?'},
            },
          ],
        },
      });
      expect(findText('1잔'), findsOneWidget);
      expect(findText('많이 마셨어요'), findsNothing);
      await tester.tap(findText('한 잔 더'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(findText('한 잔 더'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(findText('3잔'), findsOneWidget);
      expect(findText('많이 마셨어요'), findsOneWidget);
      await tester.tap(findText('물어보기'));
      await tester.pump();
      expect(asked, ['3잔이면 괜찮아?']);
    });

    testWidgets('a button from a newer server says so and does none of it', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'state': {'count': 1},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '{{count}}잔'},
            {
              'type': 'button',
              'label': '기록하고 공유',
              'action': [
                {'type': 'set', 'key': 'count', 'expr': 'count + 1'},
                {'type': 'share', 'text': '{{count}}잔'},
              ],
            },
            {
              'type': 'button',
              'label': '근무표 열기',
              'action': {'type': 'open', 'page': 'duty_roster'},
            },
          ],
        },
      });
      await tester.tap(findText('기록하고 공유'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(findText('1잔'), findsOneWidget);
      expect(toasts, ['앱을 업데이트하면 쓸 수 있어요.']);
      await tester.tap(findText('근무표 열기'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(toasts.last, '앱을 업데이트하면 쓸 수 있어요.');
    });

    testWidgets('an item of a newer kind shows, and says it opens later', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'entity_list',
          'items': [
            {'ref': 'course:3'},
          ],
        },
        'entities': {
          'course:3': {'kind': 'course', 'id': 3, 'title': '정맥주사 실무 과정'},
        },
      });
      expect(findText('정맥주사 실무 과정'), findsOneWidget);
      // It cannot be bookmarked here, so no way to is offered.
      expect(find.byType(BookmarkToggle), findsNothing);
      await tester.tap(findText('상세 페이지 열기'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(toasts, ['앱을 업데이트하면 열 수 있어요.']);
    });

    group('a screen reader', () {
      const entities = {
        'volunteer:288': {
          'kind': 'volunteer',
          'id': 288,
          'title': '심폐소생술 교육',
          'organizationName': '보건소',
        },
      };

      void expectCard(WidgetTester tester, {required bool compact}) {
        final card = tester.getSemantics(find.byType(EntityRow));
        // The card's text once, with why it was picked, and none of its
        // buttons.
        expect('심폐소생술 교육'.allMatches(card.label), hasLength(1));
        expect(card.label, contains('기간이 길어요'));
        expect(card.label, isNot(contains('상세 페이지 열기')));
        expect(card.label, isNot(contains('북마크')));
        expect(
          card,
          isSemantics(
            hasToggledState: false,
            isButton: compact,
            hasTapAction: compact,
          ),
        );
        // The bookmark on its own, a switch that can be used.
        expect(
          tester.getSemantics(find.bySemanticsLabel('북마크')),
          isSemantics(
            isButton: true,
            hasToggledState: true,
            isToggled: false,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
      }

      testWidgets('reads a card once and reaches each of its buttons', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, {
          'v': 1,
          'root': {
            'type': 'volunteer_card',
            'ref': 'volunteer:288',
            'note': '기간이 길어요',
          },
          'entities': entities,
        });
        expectCard(tester, compact: false);
        expect(
          tester.getSemantics(find.bySemanticsLabel('상세 페이지 열기')),
          isSemantics(isButton: true, hasTapAction: true),
        );
        semantics.dispose();
      });

      testWidgets('opens a small card from it, the bookmark beside it', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, {
          'v': 1,
          'root': {
            'type': 'entity_list',
            'layout': 'carousel',
            'items': [
              {'ref': 'volunteer:288', 'note': '기간이 길어요'},
            ],
          },
          'entities': entities,
        });
        expectCard(tester, compact: true);
        expect(find.bySemanticsLabel('상세 페이지 열기'), findsNothing);
        semantics.dispose();
      });
    });

    testWidgets('small cards are as tall as the longest reason needs', (
      tester,
    ) async {
      const reason = '집에서 가깝고 3교대가 없어서 신규에게 부담이 적고, 교육 기간이 길어 적응하기 좋아요';
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'entity_list',
          'layout': 'carousel',
          'items': [
            {'ref': 'job:1', 'note': reason},
            {'ref': 'job:2', 'note': '가까워요'},
          ],
        },
        'entities': {
          'job:1': {
            'title': '2026년 하반기 신규 간호사 및 경력 간호사 공개채용 공고',
            'companyName': '듀잇병원',
            'employmentType': '정규직',
          },
          'job:2': {'title': '병동 간호사'},
        },
      });

      expect(tester.takeException(), isNull);
      Rect card(String text) => tester.getRect(
        find
            .ancestor(of: findText(text), matching: find.byType(Container))
            .first,
      );
      expect(
        tester.getRect(findText(reason)).bottom,
        lessThan(card(reason).bottom),
      );
      expect(card('가까워요').height, card(reason).height);
    });

    testWidgets('a long name in a chart\'s legend goes on to the next line', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'chart',
          'kind': 'bar',
          'labels': ['1월', '2월'],
          'series': [
            {
              'name': '서울특별시 상급종합병원 신규 간호사 평균 초봉 (수당과 상여금을 모두 더하고 세금을 떼기 전)',
              'values': [3, 5],
            },
            {
              'name': '전국 평균',
              'values': [2, 4],
            },
          ],
        },
      });
      expect(tester.takeException(), isNull);
    });

    testWidgets("a chart's text is in the app's font", (tester) async {
      await (FontLoader(
        FontFamily.pretendard,
      )..addFont(rootBundle.load(Assets.fonts.pretendardRegular))).load();
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'chart',
          'kind': 'bar',
          'labels': ['1월', '2월'],
          'series': [
            {
              'name': '공고',
              'values': [10, 20],
            },
          ],
        },
      });
      final texts = <ui.Paragraph>[];
      expect(
        find.descendant(
          of: find.byType(WidgetChart),
          matching: find.byType(CustomPaint),
        ),
        paints..everything((method, arguments) {
          if (method == #drawParagraph) {
            texts.add(arguments[0] as ui.Paragraph);
          }
          return true;
        }),
      );
      expect(texts, isNotEmpty);
      for (final text in texts) {
        // Each starts with a digit: narrow, where the font of tests has
        // squares for every letter.
        final digit = text.getGlyphInfoAt(0)!.graphemeClusterLayoutBounds;
        expect(digit.width, lessThan(digit.height * .8));
      }
    });

    testWidgets('a line with a value missing is filled only under itself', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'chart',
          'kind': 'line',
          'labels': ['1월', '2월', '3월', '4월', '5월'],
          'series': [
            {
              'name': '공고',
              'values': [10, 14, null, 6, 20],
            },
          ],
        },
      });
      final fills = <Path>[];
      expect(
        find.descendant(
          of: find.byType(WidgetChart),
          matching: find.byType(CustomPaint),
        ),
        paints..everything((method, arguments) {
          if (method == #drawPath && (arguments[1] as Paint).shader != null) {
            fills.add(arguments[0] as Path);
          }
          return true;
        }),
      );
      final fill = fills.single;
      final bounds = fill.getBounds();

      /// Whether it is filled at the foot of the chart, [month] months in.
      bool filledAt(double month) => fill.contains(
        Offset(bounds.left + bounds.width * month / 4, bounds.bottom - 1),
      );
      expect(filledAt(.5), isTrue);
      expect(filledAt(1.5), isFalse);
      expect(filledAt(2), isFalse);
      expect(filledAt(2.5), isFalse);
      expect(filledAt(3.5), isTrue);
    });

    testWidgets('reads what a checklist says about an item', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'checklist',
          'bind': 'done',
          'items': [
            {'id': 'c1', 'label': '서류'},
            {'id': 'c2', 'label': '면접', 'description': '복장 확인'},
          ],
        },
      });
      expect(find.bySemanticsLabel('서류'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('면접, 복장 확인')),
        isSemantics(
          hasCheckedState: true,
          isChecked: false,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets("a checklist is in the app's font", (tester) async {
      await pump(tester, {
        'v': 1,
        'root': {
          'type': 'checklist',
          'bind': 'done',
          'items': [
            {'id': 'c1', 'label': '서류'},
          ],
        },
      });

      expect(fontOf(tester, find.text('서류')), FontFamily.pretendard);
    });

    testWidgets('choices, answers and buttons can be pressed by voice', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      Map<String, dynamic> choice(String bind, String style, String label) => {
        'type': 'choice',
        'bind': bind,
        'style': style,
        'options': [
          {'label': label, 'value': 1},
          {'label': '$label 아님', 'value': 2},
        ],
      };
      await pump(tester, {
        'v': 1,
        'state': {'shift': 2, 'ward': 2, 'years': 2, 'count': 0},
        'root': {
          'type': 'column',
          'children': [
            choice('shift', 'chips', '나이트'),
            choice('ward', 'buttons', '중환자실'),
            choice('years', 'radio', '신규'),
            {
              'type': 'quiz',
              'questions': [
                {
                  'prompt': '정상 체온은?',
                  'choices': [
                    {'label': '36.5도', 'value': 1},
                    {'label': '40도', 'value': 2},
                  ],
                  'answer': 1,
                },
              ],
            },
            {
              'type': 'button',
              'label': '더하기',
              'action': {'type': 'set', 'key': 'count', 'expr': 'count + 1'},
            },
            {'type': 'text', 'value': '{{shift}}{{ward}}{{years}}{{count}}'},
          ],
        },
      });
      expect(findText('2220'), findsOneWidget);
      for (final label in ['나이트', '중환자실', '신규', '36.5도', '더하기']) {
        tester.semantics.tap(find.semantics.byLabel(label));
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(findText('1111'), findsOneWidget);
      expect(find.bySemanticsLabel('36.5도, 정답'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a switch is one of its own that a screen reader can use', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, {
        'v': 1,
        'state': {'night': false},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '야간 근무를 넣으면 시급이 달라져요'},
            {'type': 'toggle', 'bind': 'night', 'label': '야간 포함'},
          ],
        },
      });
      expect(
        tester.getSemantics(find.bySemanticsLabel('야간 포함')),
        isSemantics(
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('keeps its values when it is built again for the same turn', (
      tester,
    ) async {
      final turn = ChatTurn(clientMessageId: 'c2', userText: '질문');
      final json = {
        'v': 1,
        'id': 'w_keep',
        'state': {'on': false},
        'root': {'type': 'toggle', 'bind': 'on', 'label': '켜기'},
      };
      await pump(tester, json, turn: turn);
      await tester.tap(findText('켜기'));
      await tester.pump();
      await pump(tester, {...json}, turn: turn);
      final runtime = turn.partState[0]! as WidgetRuntime;
      expect(runtime.value('on'), isTrue);
    });

    testWidgets('shows the text the server made of a widget it cannot draw', (
      tester,
    ) async {
      await pump(tester, {
        'v': 9,
        'root': {'type': 'hologram'},
      });
      expect(findText('대신 보여 줄 글'), findsOneWidget);
    });

    testWidgets('shows that text in place of a widget with a newer node', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'title': '병동 비교',
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '세 병동을 견줘 봤어요'},
            {'type': 'map', 'pins': []},
          ],
        },
      });
      expect(findText('대신 보여 줄 글'), findsOneWidget);
      expect(findText('세 병동을 견줘 봤어요'), findsNothing);
      expect(findText('병동 비교'), findsNothing);
    });

    testWidgets('says where to see a newer widget that comes with no text', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'root': {'type': 'map', 'pins': []},
      }, fallback: '');
      expect(findText('이 내용은 앱을 업데이트하면 볼 수 있어요.'), findsOneWidget);
    });

    testWidgets('shows nothing for a widget that came broken and bare', (
      tester,
    ) async {
      await pump(tester, {'v': 1}, fallback: '');
      expect(findTextContaining('업데이트'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a quiz that is the whole widget is named once, by its card', (
      tester,
    ) async {
      Map<String, dynamic> quiz({String? title}) => {
        'type': 'quiz',
        'title': ?title,
        'questions': [
          {
            'id': 'q1',
            'prompt': '정상 체온은 36.5도 안팎이다',
            'choices': [
              {'label': 'O', 'value': true},
              {'label': 'X', 'value': false},
            ],
            'answer': true,
          },
        ],
      };

      await pump(tester, {
        'v': 1,
        'id': 'w_both',
        'title': '기초 퀴즈',
        'root': quiz(title: '간호사 기초 퀴즈'),
      });
      expect(findText('기초 퀴즈'), findsOneWidget);
      expect(findText('간호사 기초 퀴즈'), findsNothing);
      expect(findText('1 / 1'), findsOneWidget);
      expect(findText('정답 0 · 오답 0'), findsOneWidget);
      await tester.tap(findText('○'));
      await tester.pumpAndSettle();
      expect(findText('정답 1 · 오답 0'), findsOneWidget);

      await pump(tester, {
        'v': 1,
        'id': 'w_own',
        'root': {
          'type': 'card',
          'children': [quiz(title: '간호사 기초 퀴즈')],
        },
      });
      expect(findText('간호사 기초 퀴즈'), findsOneWidget);
      expect(findText('퀴즈'), findsNothing);

      // Beside other things, a quiz says what it is itself.
      await pump(tester, {
        'v': 1,
        'id': 'w_among',
        'title': '오늘 공부',
        'root': {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': '먼저 풀어 보세요'},
            quiz(),
          ],
        },
      });
      expect(findText('퀴즈'), findsOneWidget);
      expect(findTextContaining('오답'), findsNothing);
    });

    testWidgets('the next question stays put when it is answered', (
      tester,
    ) async {
      Map<String, dynamic> question(String id, String prompt) => {
        'id': id,
        'prompt': prompt,
        'choices': [
          {'label': 'O', 'value': true},
          {'label': 'X', 'value': false},
        ],
        'answer': true,
      };
      await pump(tester, {
        'v': 1,
        'id': 'w_two',
        'root': {
          'type': 'quiz',
          'questions': [
            question('q1', '정상 체온은 36.5도 안팎이다'),
            question('q2', '성인 맥박은 분당 60~100회다'),
          ],
        },
      });
      await tester.tap(findText('○'));
      await tester.pumpAndSettle();
      await tester.tap(findText('다음 문제'));
      await tester.pumpAndSettle();
      expect(kept, isNotEmpty);

      await tester.tap(findText('○'));
      await tester.pump(const Duration(milliseconds: 50));
      // Not slid out and in again, as if it had just come.
      expect(findTextContaining('성인 맥박은 분당 60~100회다'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(findText('정답 2 · 오답 0'), findsOneWidget);
    });

    testWidgets('tapping on to the next question twice passes over none', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_three',
        'root': {
          'type': 'quiz',
          'questions': [
            for (var i = 1; i <= 3; i++)
              {
                'id': 'q$i',
                'prompt': '문제 $i',
                'choices': [
                  {'label': 'O', 'value': true},
                  {'label': 'X', 'value': false},
                ],
                'answer': true,
              },
          ],
        },
      });
      await tester.tap(findText('○'));
      await tester.pumpAndSettle();

      final next = tester.getCenter(findText('다음 문제'));
      await tester.tapAt(next);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(next);
      await tester.pumpAndSettle();

      expect(findText('2 / 3'), findsOneWidget);
      expect(findText('Q2. 문제 2'), findsOneWidget);
    });

    testWidgets('no widget says the AI made it: the chat already does', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_calc',
        'title': '수액 주입 속도',
        'state': {'volume': 1000, 'hours': 8},
        'computed': {'mlh': 'round(volume / hours, 1)'},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'slider',
              'bind': 'volume',
              'min': 50,
              'max': 3000,
              'step': 50,
              'label': '총 수액량',
              'unit': 'mL',
            },
            {'type': 'stat', 'label': '시간당', 'value': '{{mlh}} mL/h'},
          ],
        },
      });
      expect(findText('수액 주입 속도'), findsOneWidget);
      expect(findText('125 mL/h'), findsOneWidget);
      expect(findTextContaining('AI'), findsNothing);

      await pump(tester, {
        'v': 1,
        'id': 'w_picks',
        'root': {
          'type': 'entity_list',
          'items': [
            {'ref': 'volunteer:288'},
          ],
        },
        'entities': {
          'volunteer:288': {
            'kind': 'volunteer',
            'id': 288,
            'title': '심폐소생술 교육',
          },
        },
      });
      expect(findText('심폐소생술 교육'), findsOneWidget);
      expect(findTextContaining('AI'), findsNothing);
    });

    testWidgets('a slider runs in line with its label', (tester) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_volume',
        'state': {'volume': 1000},
        'root': {
          'type': 'slider',
          'bind': 'volume',
          'min': 50,
          'max': 3000,
          'step': 50,
          'label': '총 수액량',
          'unit': 'mL',
        },
      });
      expect(
        tester.getTopLeft(findText('50mL')).dx,
        tester.getTopLeft(findText('총 수액량')).dx,
      );
      expect(
        tester.getTopRight(findText('3000mL')).dx,
        tester.getTopRight(findText('1000mL')).dx,
      );
      expect(tester.getSize(find.byType(Slider)).height, 44);
    });

    testWidgets('a slider given no step moves by ones over whole numbers', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_hours',
        'state': {'hours': 8, 'ratio': .5},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'slider',
              'bind': 'hours',
              'min': 1,
              'max': 24,
              'label': '주입 시간',
              'unit': '시간',
            },
            {'type': 'slider', 'bind': 'ratio', 'min': 0, 'max': 1},
          ],
        },
      });
      final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
      expect(sliders.first.divisions, 23);
      expect(sliders.last.divisions, isNull);
      await tester.drag(find.byType(Slider).first, const Offset(-97, 0));
      await tester.pump();
      final hours = [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          if (text.data case final data? when data.endsWith('시간')) data,
      ];
      expect(hours, isNot(contains('8시간')));
      expect(hours.where((shown) => shown.contains('.')), isEmpty);
    });

    testWidgets('a value set between steps shows as the sums use it', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_weight',
        'state': {'weight': 62.5},
        'computed': {'dose': 'weight * 2'},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'slider',
              'bind': 'weight',
              'min': 30,
              'max': 150,
              'label': '체중',
              'unit': 'kg',
            },
            {'type': 'stat', 'label': '용량', 'value': '{{dose}} mg'},
          ],
        },
      });
      expect(findText('62.5kg'), findsOneWidget);
      expect(findText('125 mg'), findsOneWidget);
    });

    testWidgets('postings and events that follow one another are ruled apart', (
      tester,
    ) async {
      Map<String, dynamic> job(String title) => {
        'title': title,
        'companyName': '한빛병원',
        'deadlineText': '상시채용',
        'isActive': true,
      };
      await pump(tester, {
        'v': 1,
        'id': 'w_rows',
        'state': {},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'entity_list',
              'items': [
                {'ref': 'job:1'},
                {'ref': 'job:2'},
              ],
            },
            {'type': 'event_card', 'ref': 'event:9'},
            {'type': 'text', 'value': '하나 더 있어요'},
            {'type': 'job_card', 'ref': 'job:3'},
          ],
        },
        'entities': {
          'job:1': job('첫 공고'),
          'job:2': job('둘째 공고'),
          'job:3': job('셋째 공고'),
          'event:9': {'title': '봄 학술대회', 'typeName': '학술대회'},
        },
      });
      expect(findText('봄 학술대회'), findsOneWidget);
      final rules = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.constraints?.minHeight == 1 &&
            widget.constraints?.maxHeight == 1,
      );
      // Inside the list, the list against the event: none by the text.
      expect(rules, findsNWidgets(2));
      final event = tester.getTopLeft(findText('봄 학술대회')).dy;
      final rule = tester.getTopLeft(rules.last).dy;
      final second = tester.getTopLeft(findText('둘째 공고')).dy;
      expect(rule, inExclusiveRange(second, event));

      // One the server could not fill in takes no room and draws no line.
      await pump(tester, {
        'v': 1,
        'id': 'w_gone',
        'state': {},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'job_card', 'ref': 'job:404'},
            {
              'type': 'entity_list',
              'items': [
                {'ref': 'job:1'},
                {'ref': 'job:2'},
              ],
            },
            {'type': 'job_card', 'ref': 'job:405'},
            {'type': 'event_card', 'ref': 'event:9'},
          ],
        },
        'entities': {
          'job:1': job('첫 공고'),
          'job:2': job('둘째 공고'),
          'event:9': {'title': '봄 학술대회', 'typeName': '학술대회'},
        },
      });
      expect(rules, findsNWidgets(2));
      expect(
        tester.getTopLeft(rules.first).dy,
        greaterThan(tester.getTopLeft(findText('첫 공고')).dy),
      );
    });

    testWidgets('a fold asks to be in sight once it has opened', (
      tester,
    ) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_fold',
        'root': {
          'type': 'accordion',
          'items': [
            {
              'title': '투약 원칙',
              'children': [
                {'type': 'text', 'value': '다섯 가지를 확인해요'},
              ],
            },
          ],
        },
      });
      await tester.tap(findText('투약 원칙'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(kept, isEmpty);
      await tester.pumpAndSettle();
      expect(kept, hasLength(1));
      expect(findText('다섯 가지를 확인해요'), findsOneWidget);

      await tester.tap(findText('투약 원칙'));
      await tester.pumpAndSettle();
      expect(kept, hasLength(1));
    });

    testWidgets('a quiz picks up where it was left, here or on another '
        'phone, and each answer is saved quietly', (tester) async {
      final turn = ChatTurn(clientMessageId: 'c9', userText: '퀴즈', turnId: 9);
      turn.widgetInputs['w_quiz'] = const AssistantWidgetInputs(
        inputs: {
          'quizzes': {
            'root': {
              'answers': {'q1': false},
              'index': 0,
              'finished': false,
            },
          },
        },
        revision: 2,
      );
      await pump(tester, {
        'v': 1,
        'id': 'w_quiz',
        'root': {
          'type': 'quiz',
          'questions': [
            for (final (id, prompt) in [
              ('q1', '정상 체온은 36.5도 안팎이다'),
              ('q2', '손 위생은 환자 접촉 전에 한다'),
            ])
              {
                'id': id,
                'prompt': prompt,
                'choices': [
                  {'label': 'O', 'value': true},
                  {'label': 'X', 'value': false},
                ],
                'answer': true,
              },
          ],
        },
      }, turn: turn);
      expect(findText('아쉬워요. 정답은 O'), findsOneWidget);
      expect(backend.saved, isEmpty, reason: 'showing it again is no change');

      Map<String, Object?> saved(Map<String, Object?> answers, int index) => {
        'state': <String, Object?>{},
        'quizzes': {
          'root': {'answers': answers, 'index': index, 'finished': false},
        },
      };
      await tester.tap(findText('다음 문제'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      final (turnId, widgetId, first) = backend.saved.single;
      expect((turnId, widgetId), (9, 'w_quiz'));
      expect(first, saved({'q1': false}, 1));

      await tester.tap(findText('○'));
      await tester.pump(const Duration(seconds: 1));
      expect(backend.saved.last.$3, saved({'q1': false, 'q2': true}, 1));
      expect(turn.widgetInputs['w_quiz']?.revision, 2);

      // Answered on another phone meanwhile: it shows as it was left there.
      turn.runtimeOf('w_quiz')!.importInputs({
        'quizzes': {
          'root': {
            'answers': {'q1': true, 'q2': true},
            'index': 1,
            'finished': true,
          },
        },
      });
      await tester.pumpAndSettle();
      expect(findText('2문제 완료'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(backend.saved, hasLength(2), reason: 'taking it in is no change');
    });

    testWidgets('grades a quiz and asks about what was missed', (tester) async {
      await pump(tester, {
        'v': 1,
        'id': 'w_quiz',
        'root': {
          'type': 'quiz',
          'reviewPrompt': '틀린 문제 설명해줘: {{wrong}}',
          'questions': [
            {
              'id': 'q1',
              'prompt': '정상 체온은 36.5도 안팎이다',
              'choices': [
                {'label': 'O', 'value': true},
                {'label': 'X', 'value': false},
              ],
              'answer': true,
              'explanation': '36.5~37.5도예요',
            },
          ],
        },
      });
      await tester.tap(findText('✕'));
      await tester.pumpAndSettle();
      expect(findText('아쉬워요. 정답은 O'), findsOneWidget);
      await tester.tap(findText('결과 보기'));
      await tester.pumpAndSettle();
      expect(findText('틀린 문제 복습'), findsOneWidget);
      await tester.tap(findText('틀린 문제 복습'));
      await tester.pump();
      expect(asked.single, '틀린 문제 설명해줘: 정상 체온은 36.5도 안팎이다 (정답: O)');
    });
  });

  testWidgets('the color tokens become the app colors', (tester) async {
    late String themed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            themed = SvgTemplate.theme(
              '<svg><rect fill="@primary" stroke="@text"/><rect fill="@nope"/></svg>',
              AssistantColors.of(context),
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(
      themed,
      matches(
        RegExp(
          r'^<svg><rect fill="#[0-9a-f]{6}" stroke="#[0-9a-f]{6}"/><rect fill="@nope"/></svg>$',
        ),
      ),
    );
  });

  testWidgets('insets on a card stand apart from it in light and dark', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      late AssistantColors colors;
      await tester.pumpWidget(
        // Not through the app's theme, which eases from one to the other.
        MaterialApp(
          home: Theme(
            data: theme,
            child: Builder(
              builder: (context) {
                colors = AssistantColors.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(colors.subtleFill, isNot(colors.surface));
    }
  });
}
