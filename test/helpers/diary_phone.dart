import 'dart:math';
import 'dart:typed_data';

import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_engine.dart';
import 'package:duty_it/app/services/diary/diary_ledger.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'vault_line.dart';
import 'fake_diary_server.dart';
import 'memory_box.dart';
import 'own_pictures.dart';

/// A phone on which a locked diary is open, with nothing on its screen.
class DiaryPhone {
  DiaryPhone._(this.line, this.cipher, this.mostPages);

  static Future<DiaryPhone> open(
    FakeDiaryServer server, {
    required int device,
    required DiaryCipher cipher,
    int mostPages = 100,
  }) async {
    server.opened[device] = cipher.vaultId;
    final phone = DiaryPhone._(
      VaultLine(server, device: device),
      cipher,
      mostPages,
    );
    await phone.start();
    phone.ledger.begin(cipher.vaultId, owner: 'A', count: 0);
    return phone;
  }

  /// An account with a locked diary turned on, and what opens it.
  static (FakeDiaryServer, DiaryCipher) account({int seed = 1}) {
    final random = Random(seed);
    final cipher = DiaryCipher(
      vaultId: DiaryCipher.newVaultId(random),
      key: DiaryCipher.newKey(random),
      random: random,
    );
    final server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf)
      ..vault = {'vaultId': cipher.vaultId};
    return (server, cipher);
  }

  final VaultLine line;
  final DiaryCipher cipher;
  final int mostPages;
  final storage = MemoryStorage();
  final files = MemoryPictures();
  var appVersion = '1';

  late DutyStore _store;
  late DiaryBook book;
  late DiaryLedger ledger;
  late DiaryEngine engine;

  /// Every time two texts were joined, or two photos met.
  final met = <DiaryMeeting>[];

  /// Starts the app with what is on the phone.
  Future<void> start() async {
    final settings = LocalBox.open(MemoryStorage());
    await settings.initStorage;
    _store = DutyStore(box: settings)..onInit();
    final box = LocalBox.open(storage);
    book = DiaryBook(
      store: _store,
      box: box,
      photos: DiaryPhotos(files: files),
      now: () => DateTime.utc(2026, 12, 18, 3),
    )..onInit();
    await book.ready;
    ledger = DiaryLedger(box)..open();
    book.onEdit = (at) => ledger.noteEdit(at, isThere: book.find(at) != null);
    engine = DiaryEngine(
      book: book,
      ledger: ledger,
      cipher: cipher,
      account: DiaryAccount(
        api: line,
        currentUid: () => line.uid,
        files: line.files,
      ),
      appVersion: appVersion,
      mostPages: mostPages,
    );
  }

  /// Closes the app and starts it once more.
  Future<void> restart() async {
    // What was written reaches the phone's memory a moment later.
    await pumpEventQueue(times: 5);
    book.onClose();
    _store.onClose();
    await start();
  }

  Future<DiaryTrouble?> sync() => engine.run(onMeeting: met.add);

  void write(DiaryDay at, String? text) => text == null
      ? book.remove(at)
      : book.edit(at, {DiaryQuestion.text.name: text});

  String? textOf(DiaryDay at) => book.find(at)?.answerTo(DiaryQuestion.text);

  List<String> linesOf(DiaryDay at) => switch (textOf(at)) {
    null || '' => const [],
    final text => text.split('\n'),
  };

  Future<String> putPhoto(DiaryDay at, Uint8List file) async {
    final hash = await book.photos.keep(file);
    book.edit(at, {DiaryPage.photoField: hash});
    return hash;
  }

  /// All that is written, by day.
  Map<DiaryDay, Map<String, dynamic>> get diary => {
    for (final page in book.pages.value.values) page.at: page.value,
  };
}
