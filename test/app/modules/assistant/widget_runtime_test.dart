import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:flutter_test/flutter_test.dart';

WidgetRuntime _runtime(Map<String, Object?> state) => WidgetRuntime(
  WidgetDocument.read({
    'v': 1,
    'id': 'w_test',
    'state': state,
    'root': {
      'type': 'column',
      'children': [
        {'type': 'number_input', 'label': '총 수액량', 'bind': 'volume'},
        {'type': 'checklist', 'bind': 'done', 'items': <Object?>[]},
      ],
    },
  })!,
);

void main() {
  group('what the user put in', () {
    test('is the state and the quizzes begun, as the server keeps them', () {
      final runtime = _runtime({'volume': 1000, 'rate': 1.5, 'memo': ''});
      runtime.set('volume', 1500);
      runtime.set('done', ['c1', 'c3']);
      runtime.quiz('root.1.t0.2')
        ..answers['q1'] = 'X'
        ..answers['q2'] = 1.0
        ..index = 1;
      runtime.quiz('root.3'); // shown, not begun
      runtime.ui['tabs:root.0'] = 1;

      expect(runtime.exportInputs(), {
        'state': {
          'volume': 1500,
          'rate': 1.5,
          'memo': '',
          'done': ['c1', 'c3'],
        },
        'quizzes': {
          'root.1.t0.2': {
            'answers': {'q1': 'X', 'q2': 1},
            'index': 1,
            'finished': false,
          },
        },
      });
      final volume =
          (runtime.exportInputs()['state']! as Map<String, Object?>)['volume'];
      expect(volume, isA<int>(), reason: 'a whole number as one');
    });

    test('leaves out what the server would turn down', () {
      final runtime = _runtime({
        'volume': 1,
        'bad-name': 1,
        'long': 'ㄱ' * 4001,
        'many': List.filled(61, 'a'),
        'deep': [
          [1],
        ],
      });
      runtime.quiz('root.x').answers['q1'] = 'O';
      runtime.quiz('root').answers['q1'] = 'O';

      final inputs = runtime.exportInputs();
      expect((inputs['state']! as Map).keys, ['volume', 'done']);
      expect((inputs['quizzes']! as Map).keys, ['root']);
    });

    test('taken in from elsewhere takes the place of all the widget holds', () {
      final runtime = _runtime({'volume': 1000, 'memo': '처음'});
      runtime.set('volume', 1500);
      runtime.set('memo', '여기서 쓴 것');
      runtime.quiz('root.1').answers['q1'] = 'O';
      var notified = 0;
      var edits = 0;
      runtime
        ..addListener(() => notified++)
        ..onEdit = () => edits++;

      runtime.importInputs({
        'state': {'volume': 2000, 'unknown': 5},
        'quizzes': {
          'root.2': {
            'answers': {'q1': 'X', 'q2': 3},
            'index': 1,
            'finished': true,
          },
        },
      });

      expect(runtime.value('volume'), 2000);
      expect(runtime.value('memo'), '처음', reason: 'not put in: as it started');
      expect(runtime.has('unknown'), isFalse);
      expect(runtime.quiz('root.1').started, isFalse);
      final quiz = runtime.quiz('root.2');
      expect(quiz.answers, {'q1': 'X', 'q2': 3.0});
      expect((quiz.index, quiz.finished), (1, true));
      expect(notified, 1);
      expect(edits, 0, reason: 'taking it in is not an edit');
    });

    test('comes back the same after going out and in', () {
      final runtime = _runtime({'volume': 1000, 'rate': .25});
      runtime.set('volume', 1234.5);
      runtime.quiz('root')
        ..answers['q1'] = true
        ..finished = true;
      final other = _runtime({'volume': 1000, 'rate': .25})
        ..importInputs(runtime.exportInputs());
      expect(other.exportInputs(), runtime.exportInputs());
    });
  });

  test('an edit is told of when the user changes something', () {
    final runtime = _runtime({'volume': 1000});
    var edits = 0;
    runtime.onEdit = () => edits++;
    runtime.set('volume', 1000);
    expect(edits, 0, reason: 'nothing changed');
    runtime.set('volume', 1100);
    runtime.reset();
    runtime.quizChanged();
    expect(edits, 3);
  });
}
