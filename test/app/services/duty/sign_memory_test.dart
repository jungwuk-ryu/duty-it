import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/memory_box.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps what a sign stands for in a box of its own', () async {
    final storage = MemoryStorage();
    final before = LocalBox.storageFactory;
    LocalBox.storageFactory = (_) => storage;
    addTearDown(() => LocalBox.storageFactory = before);

    const memory = SignMemory();
    const sign = DrawnSign(
      MarkLook(kind: MarkKind.tint, color: CaptureColor(110, 120, 220)),
    );
    Future<SignAnswer?> recalled() async =>
        (await memory.recall()).answerFor(sign, isUsable: (_) => true);
    expect(await recalled(), isNull);
    memory.learn([(sign, const SignAnswer.duty('N'))]);
    await pumpEventQueue();
    expect(await recalled(), const SignAnswer.duty('N'));
    expect(storage.saved.keys, ['signs']);
  });
}
