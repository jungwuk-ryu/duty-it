import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// A server that is never reached in these tests.
class _NoBackend implements AssistantBackend {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

WidgetPart _cards(Map<String, Map<String, dynamic>> entities) => WidgetPart({
  'v': 1,
  'id': 'w_${entities.keys.join()}',
  'root': {
    'type': 'entity_list',
    'items': [
      for (final ref in entities.keys) {'ref': ref},
    ],
  },
  'entities': entities,
}, '');

ChatTurn _answered(int id, List<TurnPart> parts) => ChatTurn.fromHistory(
  AssistantHistoryItem(
    turnId: id,
    clientMessageId: 'c-$id',
    userText: '질문 $id',
    status: 'COMPLETED',
    parts: parts,
  ),
);

void main() {
  group('EntityNames', () {
    test('names an item by the title its widget was given', () {
      final names = EntityNames({
        'volunteer:288': {'title': ' 심폐소생술 교육 '},
        'company:7': {'name': '서울병원'},
      });
      expect(names.nameOf('volunteer:288'), '심폐소생술 교육');
      expect(names.nameOf('company:7'), '서울병원');
    });

    test('names an item no widget showed by its kind, or leaves it', () {
      final names = EntityNames({
        'job:3': {'title': '  '},
      });
      expect(names.nameOf('job:3'), '채용 공고');
      expect(names.nameOf('event:1'), '행사');
      expect(names.nameOf('company:2'), '병원');
      expect(names.nameOf('volunteer:4'), '봉사 활동');
      // One of a kind from a newer server, or not a ref at all.
      expect(names.nameOf('course:5'), isNull);
      expect(names.nameOf('job:0'), isNull);
    });

    test('asks the rest of the chat for what this answer does not show', () {
      final asked = <String>[];
      final names = EntityNames(
        {
          'job:3': {'title': '병동 간호사'},
        },
        elsewhere: (ref) {
          asked.add(ref);
          return ref == 'volunteer:288' ? {'title': '심폐소생술 교육'} : null;
        },
      );
      expect(names.nameOf('job:3'), '병동 간호사');
      expect(names.nameOf('volunteer:288'), '심폐소생술 교육');
      expect(names.nameOf('volunteer:9'), '봉사 활동');
      expect(asked, ['volunteer:288', 'volunteer:9']);
    });

    test('is the same while the titles are', () {
      Map<String, dynamic>? elsewhere(String ref) => null;
      final a = EntityNames({
        'job:3': {'title': '병동 간호사', 'deadline': '2026-12-24'},
      }, elsewhere: elsewhere);
      final b = EntityNames({
        'job:3': {'title': '병동 간호사', 'deadline': '2026-12-31'},
      }, elsewhere: elsewhere);
      final c = EntityNames({
        'job:3': {'title': '수술실 간호사'},
      }, elsewhere: elsewhere);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });
  });

  test('a turn gathers the items all its widgets show', () {
    final turn = _answered(1, [
      _cards({
        'job:3': {'title': '병동 간호사'},
      }),
      const TextPart('글'),
      _cards({
        'volunteer:288': {'title': '심폐소생술 교육'},
      }),
      const WidgetPart(null, '그릴 수 없는 위젯'),
    ]);
    expect(turn.entities.keys, ['job:3', 'volunteer:288']);
    expect(turn.entities['volunteer:288']?['title'], '심폐소생술 교육');
  });

  test('the chat finds an item as the newest answer showed it', () {
    Get.testMode = true;
    final chat = AssistantChatController(backend: _NoBackend());
    chat.older.add(
      _answered(1, [
        _cards({
          'job:3': {'title': '옛 제목'},
          'event:1': {'title': '학회'},
        }),
      ]),
    );
    chat.recent.addAll([
      _answered(2, [
        _cards({
          'job:3': {'title': '새 제목'},
        }),
      ]),
      _answered(3, [const TextPart('글만')]),
    ]);
    expect(chat.entity('job:3')?['title'], '새 제목');
    expect(chat.entity('event:1')?['title'], '학회');
    expect(chat.entity('volunteer:288'), isNull);
  });
}
