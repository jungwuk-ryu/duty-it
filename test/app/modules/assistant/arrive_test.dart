import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// What cuts off the card's painting, such as its shadow, between the card
/// and the [Arrive] it comes in with.
List<RenderObject> _clipsOverCard(WidgetTester tester) {
  final top = tester.renderObject(find.byType(Arrive));
  final clips = <RenderObject>[];
  RenderObject? node = tester.renderObject(find.byType(AssistantCard)).parent;
  while (node != null) {
    if (node is RenderClipRect && node.clipBehavior != Clip.none) {
      clips.add(node);
    }
    if (identical(node, top)) break;
    node = node.parent;
  }
  return clips;
}

void main() {
  testWidgets('a card that grows in keeps its shadow once it is in', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Arrive(
                grow: true,
                child: AssistantCard(child: SizedBox(height: 120)),
              ),
              Text('아래'),
            ],
          ),
        ),
      ),
    );

    // While its room opens, what has not come in yet stays hidden.
    await tester.pump(const Duration(milliseconds: 60));
    expect(_clipsOverCard(tester), isNotEmpty);

    await tester.pumpAndSettle();
    expect(_clipsOverCard(tester), isEmpty);
  });
}
