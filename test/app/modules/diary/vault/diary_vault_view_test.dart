import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_row.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/recovery_card.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../../helpers/duty_account.dart';
import '../../../../helpers/duty_space.dart';
import '../../../../helpers/fake_diary_server.dart';
import '../../../../helpers/fake_phone_lock.dart';
import '../../../../helpers/memory_box.dart';
import '../../../../helpers/own_pictures.dart';
import '../../../../helpers/shown_text.dart';
import '../../../../helpers/turned_on_diary.dart';
import '../../../../helpers/vault_line.dart';

DiaryDay _on(int day) =>
    (role: DiaryRole.nurse, day: DateTime.utc(2026, 12, day));

void main() {
  late DutySpaceFixture duty;
  late FakePhoneLock phone;
  late VaultLine line;

  const pictures = MethodChannel('com.dutyit.app/pictures');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  /// What was saved as a picture; null where the phone cannot.
  List<Map<Object?, Object?>>? saved;
  var takesPictures = true;
  String? copied;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    phone = FakePhoneLock();
    saved = [];
    takesPictures = true;
    copied = null;
    messenger
      ..setMockMethodCallHandler(pictures, (call) async {
        if (call.method == 'canSave') return saved != null;
        if (call.method != 'save') return null;
        if (takesPictures) saved!.add(call.arguments as Map<Object?, Object?>);
        return takesPictures;
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return switch (copied) {
          final text? when call.method == 'Clipboard.getData' => {'text': text},
          _ => null,
        };
      });
  });
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(pictures, null)
      ..setMockMethodCallHandler(SystemChannels.platform, null);
    closeDutySpace();
  });

  /// December with a page about the 9th, if [isWritten], on a phone with a
  /// line to [server].
  Future<void> open(
    WidgetTester tester, {
    Widget view = const DutyRecordsView(),
    DutyRole role = DutyRole.nurse,
    bool isWritten = true,
    FakeDiaryServer? server,
    String? uid = 'A',
    bool keepsDiaries = true,
    List<GetPage<dynamic>>? routes,
    FakeDutyApi Function(DateTime Function() now)? account,
  }) async {
    line = VaultLine(
      server ?? FakeDiaryServer(hashOf: DiaryPhotos.hashOf),
      uid: uid,
    );
    line
      ..keepsDiaries = keepsDiaries
      ..names = const {1: '내 폰', 2: 'iPad'};
    duty = await DutySpaceFixture.open(
      now: '2026-12-10 12:00',
      ids: role == DutyRole.nurse ? 'O D D E E O N N N O O D' : '',
      diary: MemoryPictures(),
      phoneLock: phone,
      vault: line,
      account: account,
    );
    duty.store.saveSettings(DutySpaceSettings(role: role));
    if (isWritten) {
      duty.diary.edit(_on(9), {'text': '사흘 나이트 끝', 'mood': 'tired'});
    }
    await pumpDutyPage(
      tester,
      Scaffold(body: view),
      size: const Size(390, 3400),
      routes: routes,
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (it) => it is Semantics && it.properties.label == label,
    ),
    matching: find.byType(EditableText),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    // Sheets with the same field may lie on each other.
    await tester.enterText(field(label).last, text);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(AppNormalButton, label);

  bool isUsable(WidgetTester tester, String label) =>
      tester.widget<AppNormalButton>(button(label)).enabled;

  /// Lets a line at the bottom go, and what waits with it.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  }

  Future<void> end(WidgetTester tester) async {
    await wait(tester);
    duty.vault.onClose();
  }

  Future<void> choose(WidgetTester tester, String password) async {
    await type(tester, '비밀번호', password);
    await type(tester, '한 번 더', password);
  }

  /// Turns it on by hand, and lets the news of it go.
  Future<void> turnOn(WidgetTester tester) async {
    expect(await duty.vault.turnOn(duty.vault.prepare(vaultPassword)), isNull);
    await tester.pumpAndSettle();
    await wait(tester);
  }

  group('turning it on', () {
    testWidgets('takes a password and a code that is kept', (tester) async {
      await open(tester);
      expect(find.text('이 기기에만 저장돼요'), findsOneWidget);
      // How the pages are locked is for their owner to say.
      phone.isOwner = false;
      await tap(tester, find.text('켜기'));
      expect(find.byType(DiaryVaultSheet), findsNothing);
      phone.isOwner = true;
      await tap(tester, find.text('켜기'));
      expect(find.text('일지 비밀번호를 정해 주세요'), findsOneWidget);
      expect(isUsable(tester, '다음'), isFalse);

      // One that is too short, and one that is not the same.
      await choose(tester, 'river');
      expect(isUsable(tester, '다음'), isFalse);
      await type(tester, '비밀번호', vaultPassword);
      expect(findText('한 번 더 친 비밀번호가 달라요'), findsNothing);
      await type(tester, '한 번 더', 'river-cloud-lamp-tigre');
      expect(findText('한 번 더 친 비밀번호가 달라요'), findsOneWidget);
      expect(isUsable(tester, '다음'), isFalse);
      await type(tester, '한 번 더', vaultPassword);
      await tap(tester, button('다음'));

      // Nothing has gone to the account before the code is kept.
      expect(find.text('복구 코드를 남겨 두세요'), findsOneWidget);
      expect(line.server.vault, isNull);
      await tap(tester, find.text('종이에 적었어요'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(line.server.count, 1);
      expect(findText('일지 1장을 잠가서 보냈어요'), findsOneWidget);
      expect(find.text('잠가서 계정에 보관해요'), findsOneWidget);
      expect(findText('다른 기기에서도 보여요'), findsOneWidget);
      expect(findText('일지 1장을 잠가서 보관하고 있어요'), findsOneWidget);
      await end(tester);
    });

    testWidgets('one that the app came up with is there twice', (tester) async {
      await open(tester);
      await tap(tester, find.text('켜기'));
      await tap(tester, find.text('추천 받기'));
      String shown(String label) =>
          tester.widget<EditableText>(field(label)).controller.text;
      final first = shown('비밀번호');
      expect(first, isNotEmpty);
      expect(shown('한 번 더'), first);
      // It has to be read to be kept, all of it.
      final password = tester.state<EditableTextState>(field('비밀번호'));
      expect(password.widget.obscureText, isFalse);
      expect(password.renderEditable.maxScrollExtent, 0);
      expect(isUsable(tester, '다음'), isTrue);
      await tap(tester, find.text('다른 걸로'));
      expect(shown('비밀번호'), isNot(first));
      expect(shown('한 번 더'), shown('비밀번호'));
      // Whoever changes it has to say it again.
      await type(tester, '비밀번호', '${shown('비밀번호')}x');
      expect(shown('한 번 더'), isEmpty);
      expect(isUsable(tester, '다음'), isFalse);
      await end(tester);
    });

    testWidgets('the code goes to the photos, or says why not', (tester) async {
      await open(tester);
      await tap(tester, find.text('켜기'));
      await choose(tester, vaultPassword);
      await tap(tester, button('다음'));
      Future<void> save() async {
        await tester.tap(find.text('사진으로 저장하고 켜기'));
        // It is drawn beside the test's own clock.
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      takesPictures = false;
      await save();
      expect(findTextContaining('사진에 저장하지 못했어요'), findsOneWidget);
      expect(line.server.vault, isNull);
      takesPictures = true;
      await save();
      final {'picture': picture as Uint8List, 'name': name} = saved!.single;
      // A PNG.
      expect(picture.sublist(1, 4), 'PNG'.codeUnits);
      expect(name, '듀잇 일지 복구 코드.png');
      expect(line.server.vault, isNotNull);
      await end(tester);
    });

    testWidgets('a phone that saves no pictures copies the code', (
      tester,
    ) async {
      saved = null;
      await open(tester);
      await tap(tester, find.text('켜기'));
      await choose(tester, vaultPassword);
      await tap(tester, button('다음'));
      expect(find.text('사진으로 저장하고 켜기'), findsNothing);
      await tap(tester, find.text('복사하고 켜기'));
      expect(copied, matches(RegExp(r'^([0-9A-Z]{4} ){5}[0-9A-Z]{4}$')));
      expect(line.server.vault, isNotNull);
      await end(tester);
    });

    testWidgets('without a connection the same code is tried again', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, find.text('켜기'));
      await choose(tester, vaultPassword);
      await tap(tester, button('다음'));
      line.travel = () => Travel.losesRequest;
      await tap(tester, find.text('복사하고 켜기'));
      expect(findTextContaining('연결되지 않아 켜지 못했어요'), findsOneWidget);
      final first = copied;
      // It is kept already.
      expect(find.text('종이에 적었어요'), findsNothing);

      // Whoever goes back for another password keeps the code.
      Navigator.of(tester.element(find.text('다시 켜기'))).pop();
      await tester.pumpAndSettle();
      await choose(tester, 'second-thoughts-here');
      line.travel = () => Travel.arrives;
      await tap(tester, button('다음'));
      copied = null;
      await tap(tester, find.text('복사하고 켜기'));
      expect(copied, first);
      expect(find.byType(ConditionSheet), findsNothing);
      expect(line.server.count, 1);
      await end(tester);
    });

    testWidgets('another device may have been faster', (tester) async {
      await open(tester);
      await tap(tester, find.text('켜기'));
      await choose(tester, 'mine-would-have-been');
      await tap(tester, button('다음'));
      final (server, _) = await turnedOn([3, 4]);
      line.server = server;
      await tap(tester, find.text('종이에 적었어요'));
      expect(find.text('일지 비밀번호를 넣어 주세요'), findsOneWidget);
      expect(findTextContaining('다른 기기에서 이미 켰어요'), findsOneWidget);
      await type(tester, '비밀번호', vaultPassword);
      expect(findTextContaining('다른 기기에서 이미 켰어요'), findsNothing);
      await tap(tester, button('열기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(duty.diary.pages.value, hasLength(3));
      await end(tester);
    });

    testWidgets('a guest hears what it is good for, and signs in', (
      tester,
    ) async {
      await open(
        tester,
        uid: null,
        routes: [
          GetPage(
            name: Routes.LOGIN,
            page: () => const Scaffold(body: Text('로그인 화면')),
          ),
        ],
      );
      await tap(tester, find.text('켜기'));
      expect(findText('듀잇도 못 읽어요'), findsOneWidget);
      await tap(tester, find.text('로그인하기'));
      expect(find.text('로그인 화면'), findsOneWidget);
      // The account has one already.
      final (server, _) = await turnedOn([3]);
      line.server = server;
      duty.signInWithDiary(line);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('일지 비밀번호를 넣어 주세요'), findsOneWidget);
      await end(tester);
    });

    testWidgets('nobody reads a secret in the app switcher', (tester) async {
      await open(tester);
      await tap(tester, find.text('켜기'));
      bool isSeen(Finder secret) => tester
          .widget<Visibility>(
            find.ancestor(of: secret, matching: find.byType(Visibility)).first,
          )
          .visible;

      await choose(tester, vaultPassword);
      duty.diaryLock.isOutOfSight.value = true;
      await tester.pumpAndSettle();
      // It is only dots.
      expect(isSeen(field('비밀번호')), isTrue);
      await tap(tester, find.byIcon(Icons.visibility_off_outlined));
      expect(isSeen(field('비밀번호')), isFalse);
      expect(isSeen(field('한 번 더')), isFalse);
      duty.diaryLock.isOutOfSight.value = false;
      await tester.pumpAndSettle();
      expect(isSeen(field('비밀번호')), isTrue);

      await tap(tester, button('다음'));
      expect(isSeen(find.byType(RecoveryCard)), isTrue);
      duty.diaryLock.isOutOfSight.value = true;
      await tester.pumpAndSettle();
      expect(isSeen(find.byType(RecoveryCard)), isFalse);
      await end(tester);
    });

    testWidgets('an older server is not spoken of', (tester) async {
      await open(tester, keepsDiaries: false);
      expect(find.byType(DiaryVaultRow), findsNothing);
      expect(find.text('이 기기에만 저장돼요'), findsOneWidget);
      await end(tester);
    });
  });

  group('opening it', () {
    testWidgets('takes the password once, and no face as well', (tester) async {
      final (server, _) = await turnedOn([3, 4, 9]);
      await open(tester, server: server, isWritten: false);
      expect(find.text('아직 잠겨 있어요'), findsOneWidget);
      expect(
        find.textContaining('잠긴 일지 3장', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(SmallPage), findsNothing);
      await tap(tester, find.byType(LockedPages));
      expect(findText('한 번만 넣으면 3장이 모두 열려요'), findsOneWidget);
      expect(isUsable(tester, '열기'), isFalse);

      await type(tester, '비밀번호', 'river-cloud-lamp-tigre');
      await tap(tester, button('열기'));
      expect(findTextContaining('비밀번호가 달라요'), findsOneWidget);
      expect(find.byType(SmallPage), findsNothing);
      await type(tester, '비밀번호', vaultPassword);
      expect(findTextContaining('비밀번호가 달라요'), findsNothing);
      await tap(tester, button('열기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(phone.asked, 0);
      expect(find.byType(SmallPage), findsNWidgets(3));
      expect(findText('일지 3장을 열었어요'), findsOneWidget);
      await end(tester);
    });

    testWidgets('what is written here waits beside what is locked', (
      tester,
    ) async {
      final (server, _) = await turnedOn([3, 9]);
      await open(tester, server: server);
      await duty.diaryLock.open();
      await tester.pumpAndSettle();
      expect(find.byType(SealedPage), findsOneWidget);
      expect(find.byType(SmallPage), findsOneWidget);
      await tap(tester, find.byType(SealedPage));
      await type(tester, '비밀번호', vaultPassword);
      await tap(tester, button('열기'));
      expect(find.byType(SealedPage), findsNothing);
      expect(find.byType(SmallPage), findsNWidgets(2));
      expect(findText('일지 2장을 열었어요 · 같은 날 쓴 1장은 이어 붙였어요'), findsOneWidget);
      expect(
        duty.diary.find(_on(9))!.answerTo(DiaryQuestion.text),
        '아이패드에서 쓴 9일\n사흘 나이트 끝',
      );
      await end(tester);
    });

    testWidgets('a forgotten password is replaced with the code', (
      tester,
    ) async {
      final (server, _) = await turnedOn([3]);
      await open(tester, server: server, isWritten: false);
      await tap(tester, find.text('열기'));
      await tap(tester, find.text('비밀번호를 잊었어요'));
      expect(findText('iPad에는 일지가 열려 있어요'), findsOneWidget);
      await tap(tester, findText('복구 코드로 열기'));
      expect(isUsable(tester, '다음'), isFalse);

      // As it is read off a paper, and with one letter wrong.
      await type(tester, '복구 코드', '7k3q 9xpm-2fta hb4w 6zrc n8d');
      expect(findText('1자 남았어요'), findsOneWidget);
      await type(tester, '복구 코드', '7k3q 9xpm-2fta hb4w 6zrc n8df');
      await tap(tester, button('다음'));
      expect(findTextContaining('이 코드로는 열리지 않아요'), findsOneWidget);
      await type(tester, '복구 코드', '');
      // Nothing there, or an iPhone whose owner did not allow it.
      copied = null;
      await tap(tester, find.text('붙여넣기'));
      expect(findTextContaining('붙여 넣지 못했어요'), findsOneWidget);
      copied = 'ㅤ7K3Q 9XPM 2FTA HB4W 6ZRC N8DE ';
      await tap(tester, find.text('붙여넣기'));
      expect(findText('다 적었어요'), findsOneWidget);
      await tap(tester, button('다음'));
      expect(find.text('새 비밀번호를 정해 주세요'), findsOneWidget);
      await choose(tester, 'brand-new-password');
      await tap(tester, button('바꾸고 열기'));
      expect(find.byType(ConditionSheet), findsNothing);
      expect(find.byType(SmallPage), findsOneWidget);
      expect((await duty.vault.tryToOpen(vaultPassword)).trouble, isNotNull);
      expect(
        (await duty.vault.tryToOpen('brand-new-password')).trouble,
        isNull,
      );
      await end(tester);
    });

    testWidgets('with both lost it can only begin anew', (tester) async {
      final (server, _) = await turnedOn([3]);
      await open(tester, server: server);
      await tap(tester, find.text('열기').first);
      await tap(tester, find.text('비밀번호를 잊었어요'));
      await tap(tester, findText('잠긴 일지를 지우고 새로 시작하기'));
      expect(findText('계정에 잠가 둔 일지 1장을 지울까요?'), findsOneWidget);
      await tap(tester, find.text('취소'));
      expect(server.vault, isNotNull);
      await tap(tester, findText('잠긴 일지를 지우고 새로 시작하기'));
      await tap(tester, find.text('지우고 새로 시작하기'));
      expect(server.vault, isNull);
      // What was written here is still here, and waits for a new password.
      expect(find.text('일지 비밀번호를 정해 주세요'), findsOneWidget);
      expect(duty.diary.find(_on(9)), isNotNull);
      await end(tester);
    });
  });

  group('what another account left', () {
    /// December with a page that A wrote, where B is signed in now.
    Future<void> handedOver(WidgetTester tester, {FakeDiaryServer? to}) async {
      await open(tester);
      line.server = to ?? FakeDiaryServer(hashOf: DiaryPhotos.hashOf);
      duty.signInWithDiary(line, uid: 'B');
      await tester.pumpAndSettle();
    }

    testWidgets('is asked about first, and stays here', (tester) async {
      await handedOver(tester);
      await tap(tester, find.text('켜기'));
      expect(find.text('다른 계정에서 쓴 일지가 있어요'), findsOneWidget);
      expect(find.text('이 기기에 있는 1장을 어떻게 할까요?'), findsOneWidget);
      await tap(tester, find.text('함께 보관하기'));
      expect(findTextContaining('이 계정에도 보관해요'), findsOneWidget);
      await tap(tester, find.text('이 기기에만 두기'));
      expect(findText('이 계정에는 올리지 않고 이 기기에서만 볼 수 있어요.'), findsOneWidget);
      await tap(tester, button('다음'));
      // Nor is it shown as one that the server gets.
      expect(find.text('일지 비밀번호를 정해 주세요'), findsOneWidget);
      expect(
        tester.widget<SmallPage>(find.byType(SmallPage).last).page.gist,
        isNot(contains('사흘 나이트 끝')),
      );
      await choose(tester, vaultPassword);
      await tap(tester, button('다음'));
      await tap(tester, find.text('종이에 적었어요'));
      expect(line.server.vault, isNotNull);
      expect(line.server.count, 0);
      expect(findText('켰어요 · 이제 쓰는 일지는 잠가서 계정에도 보관해요'), findsOneWidget);
      expect(find.text('1장은 이 기기에만 있어요'), findsOneWidget);
      unawaited(
        DiaryPageSheet.show(
          tester.element(find.byType(DutyRecordsView)),
          _on(9),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('다른 계정에서 쓰던 일지라 이 기기에만 저장돼요'), findsOneWidget);
      Navigator.of(tester.element(find.byType(DiaryPageSheet))).pop();
      await wait(tester);

      // Whoever thinks better of it has it go there later.
      await tap(tester, find.text('설정'));
      expect(findText('다른 계정에서 쓴 일지 1장'), findsOneWidget);
      phone.isOwner = false;
      await tap(tester, find.text('함께 보관'));
      expect(line.server.count, 0);
      phone.isOwner = true;
      await tap(tester, find.text('함께 보관'));
      expect(line.server.count, 1);
      expect(findText('일지 1장도 잠가서 보관했어요'), findsOneWidget);
      expect(findText('다른 계정에서 쓴 일지 1장'), findsNothing);
      await end(tester);
    });

    testWidgets('goes along when its owner says so', (tester) async {
      final (server, _) = await turnedOn([3, 9]);
      await handedOver(tester, to: server);
      final before = server.bodies;
      await tap(tester, find.text('열기').first);
      expect(find.text('다른 계정에서 쓴 일지가 있어요'), findsOneWidget);
      expect(phone.asked, 0);
      await tap(tester, find.text('함께 보관하기'));
      phone.isOwner = false;
      await tap(tester, button('다음'));
      expect(find.text('일지 비밀번호를 넣어 주세요'), findsNothing);
      phone.isOwner = true;
      await tap(tester, button('다음'));
      expect(find.text('일지 비밀번호를 넣어 주세요'), findsOneWidget);
      expect(server.bodies, before);
      await type(tester, '비밀번호', vaultPassword);
      await tap(tester, button('열기'));
      expect(findText('일지 2장을 열었어요 · 같은 날 쓴 1장은 이어 붙였어요'), findsOneWidget);
      expect(server.bodies, isNot(before));
      expect(duty.vault.apart.value, 0);
      await end(tester);
    });

    testWidgets('is none of what is said to go', (tester) async {
      await open(tester);
      duty.diary.edit(_on(8), {DiaryQuestion.text.name: '여드레'});
      line.server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf);
      duty.signInWithDiary(line, uid: 'B');
      await tester.pumpAndSettle();
      await tap(tester, find.text('켜기'));
      expect(find.text('이 기기에 있는 2장을 어떻게 할까요?'), findsOneWidget);
      await tap(tester, button('다음'));
      expect(find.text('일지 비밀번호를 정해 주세요'), findsOneWidget);
      expect(findTextContaining('내 일지'), findsNothing);
      expect(findText('내가 보는 글'), findsOneWidget);
      await end(tester);
    });

    testWidgets('is not said to go on where there is no page yet', (
      tester,
    ) async {
      final (server, _) = await turnedOn([]);
      await handedOver(tester, to: server);
      await tap(tester, find.text('넣기'));
      await tap(tester, button('다음'));
      expect(findText('넣으면 앞으로 쓰는 일지가 이어져요'), findsOneWidget);
      await type(tester, '비밀번호', vaultPassword);
      await tap(tester, button('열기'));
      expect(findText('열었어요 · 이제 쓰는 일지는 잠가서 계정에도 보관해요'), findsOneWidget);
      expect(server.count, 0);
      await end(tester);
    });

    testWidgets('stays here after a yes that led to nothing', (tester) async {
      await handedOver(tester);
      await tap(tester, find.text('켜기'));
      await tap(tester, find.text('함께 보관하기'));
      await tap(tester, button('다음'));
      expect(duty.vault.goesAlong(_on(9)), isTrue);
      Navigator.of(tester.element(find.byType(DiaryVaultSheet))).pop();
      await tester.pumpAndSettle();
      await tap(tester, find.text('켜기'));
      expect(find.text('다른 계정에서 쓴 일지가 있어요'), findsOneWidget);
      expect(duty.vault.goesAlong(_on(9)), isFalse);
      await end(tester);
    });

    testWidgets('is not opened by the password of the next one', (
      tester,
    ) async {
      final (server, _) = await turnedOn([3]);
      await handedOver(tester, to: server);
      await tap(tester, find.text('열기').first);
      await tap(tester, button('다음'));
      await type(tester, '비밀번호', vaultPassword);
      await tap(tester, button('열기'));
      expect(duty.vault.status.value, DiaryVaultStatus.open);
      expect(duty.diaryLock.isLocked, isTrue);
      expect(find.byType(SmallPage), findsNothing);
      expect(phone.asked, 0);
      await end(tester);
    });

    testWidgets('nor by the code that takes the place of it', (tester) async {
      final (server, _) = await turnedOn([3]);
      await handedOver(tester, to: server);
      await tap(tester, find.text('열기').first);
      await tap(tester, button('다음'));
      await tap(tester, find.text('비밀번호를 잊었어요'));
      await tap(tester, findText('복구 코드로 열기'));
      await type(tester, '복구 코드', vaultCode);
      await tap(tester, button('다음'));
      await choose(tester, 'brand-new-password');
      await tap(tester, button('바꾸고 열기'));
      expect(duty.vault.status.value, DiaryVaultStatus.open);
      expect(duty.diaryLock.isLocked, isTrue);
      expect(server.count, 1);
      await end(tester);
    });
  });

  group('whoever found the phone', () {
    testWidgets('has no page of it go to an account of theirs', (tester) async {
      // Written by a guest, whose pages go to the first account there is.
      final (server, _) = await turnedOn([3]);
      await open(tester, uid: null);
      line.server = server;
      duty.signInWithDiary(line);
      await tester.pumpAndSettle();
      expect(duty.vault.status.value, DiaryVaultStatus.closed);
      phone.isOwner = false;
      await tap(tester, find.text('열기').first);
      expect(phone.asked, 1);
      expect(find.byType(DiaryVaultSheet), findsNothing);
      phone.isOwner = true;
      await tap(tester, find.text('열기').first);
      expect(find.byType(DiaryVaultSheet), findsOneWidget);
      await end(tester);
    });

    testWidgets('cannot begin anew with a password of theirs', (tester) async {
      await open(tester);
      await turnOn(tester);
      line.server.opened.clear();
      await duty.vault.heardOfLock();
      await wait(tester);
      // The account has every page, so nobody was asked for yet.
      await tap(tester, find.text('넣기'));
      expect(phone.asked, 0);
      await tap(tester, find.text('비밀번호를 잊었어요'));
      await tap(tester, findText('잠긴 일지를 지우고 새로 시작하기'));
      await tap(tester, find.text('지우고 새로 시작하기'));
      expect(find.text('일지 비밀번호를 정해 주세요'), findsOneWidget);
      await choose(tester, 'mine-from-now-on');
      phone.isOwner = false;
      await tap(tester, button('다음'));
      expect(find.byType(RecoveryCard), findsNothing);
      phone.isOwner = true;
      await tap(tester, button('다음'));
      expect(find.byType(RecoveryCard), findsOneWidget);
      await end(tester);
    });
  });

  group('while it is open', () {
    Future<void> settings(WidgetTester tester) async {
      await open(tester);
      await duty.diaryLock.open();
      await turnOn(tester);
      await tap(tester, find.text('설정'));
      expect(find.text('다른 기기에서도 보기'), findsOneWidget);
    }

    testWidgets('the owner changes the password and the code', (tester) async {
      await settings(tester);
      final asked = phone.asked;
      phone.isOwner = false;
      await tap(tester, find.text('비밀번호 바꾸기'));
      expect(find.text('새 비밀번호를 정해 주세요'), findsNothing);
      phone.isOwner = true;
      await tap(tester, find.text('비밀번호 바꾸기'));
      expect(phone.asked, asked + 2);
      await choose(tester, 'brand-new-password');
      await tap(tester, button('바꾸기'));
      expect(findTextContaining('비밀번호를 바꿨어요'), findsOneWidget);
      expect(
        (await duty.vault.tryToOpen('brand-new-password')).trouble,
        isNull,
      );
      await wait(tester);

      await tap(tester, find.text('복구 코드 새로 만들기'));
      expect(findText('전에 받은 코드로는 열리지 않아요'), findsNothing);
      await tap(tester, find.text('복사하고 바꾸기'));
      expect(findTextContaining('복구 코드를 바꿨어요'), findsOneWidget);
      expect(
        (await duty.vault.tryToOpen(
          copied!.replaceAll(' ', ''),
          way: DiarySecret.recovery,
        )).trouble,
        isNull,
      );
      await end(tester);
    });

    testWidgets('another device is locked from here', (tester) async {
      await open(tester);
      await duty.diaryLock.open();
      await turnOn(tester);
      line.server.opened[2] = duty.safe.key!.vaultId;
      await tap(tester, find.text('설정'));
      expect(findText('이 기기 · 일지가 열려 있어요'), findsOneWidget);
      await tap(tester, find.text('잠그기'));
      expect(findText('iPad의 일지를 잠글까요?'), findsOneWidget);
      await tap(tester, find.text('잠그기').last);
      expect(line.server.isOpenOn(2), isFalse);
      expect(line.server.isOpenOn(1), isTrue);
      expect(findText('비밀번호를 넣으면 열려요'), findsOneWidget);
      expect(find.text('잠그기'), findsNothing);
      await end(tester);
    });

    testWidgets('another device may lock it meanwhile', (tester) async {
      await settings(tester);
      line.server.opened.remove(1);
      await duty.vault.heardOfLock();
      await tester.pumpAndSettle();
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findTextContaining('다른 기기에서 일지를 잠갔어요'), findsOneWidget);
      await end(tester);
    });

    testWidgets('it is taken out of the account, and stays here', (
      tester,
    ) async {
      await settings(tester);
      await tap(tester, find.text('다른 기기에서 그만 보기'));
      line.travel = () => Travel.losesRequest;
      await tap(tester, find.text('그만 보기'));
      expect(findTextContaining('연결되지 않아 지우지 못했어요'), findsOneWidget);
      expect(line.server.vault, isNotNull);
      line.travel = () => Travel.arrives;
      await wait(tester);
      await tap(tester, find.text('그만 보기'));
      expect(line.server.vault, isNull);
      expect(find.byType(ConditionSheet), findsNothing);
      expect(findText('이제 일지는 이 기기에만 있어요'), findsOneWidget);
      expect(find.byType(SmallPage), findsOneWidget);
      await end(tester);
    });

    testWidgets('a page says where it is', (tester) async {
      await open(tester);
      await duty.diaryLock.open();
      Future<void> look(String note) async {
        unawaited(
          DiaryPageSheet.show(
            tester.element(find.byType(DutyRecordsView)),
            _on(9),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(DiaryPageSheet),
            matching: find.text(note),
          ),
          findsOneWidget,
        );
      }

      Future<void> close() async {
        Navigator.of(tester.element(find.byType(DiaryPageSheet))).pop();
        await tester.pumpAndSettle();
      }

      await look('이 기기에만 저장돼요');
      await close();
      await turnOn(tester);
      await look('잠가서 계정에도 저장돼요');
      line.travel = () => Travel.losesRequest;
      duty.diary.edit(_on(9), {'text': '지하 탈의실에서'});
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('이 기기에 저장 · 연결되면 잠가서 보내요'), findsOneWidget);
      line.travel = () => Travel.arrives;
      duty.diary.edit(_on(9), {'text': '가' * 30000});
      await wait(tester);
      expect(findText('계정에는 보내지 못했어요'), findsOneWidget);
      expect(findTextContaining('조금 줄여 주세요'), findsOneWidget);
      duty.diary.edit(_on(9), {'text': '짧게'});
      await wait(tester);
      expect(findText('계정에는 보내지 못했어요'), findsNothing);
      await end(tester);
    });

    testWidgets('of two photos the person keeps one', (tester) async {
      await open(tester);
      await duty.diaryLock.open();
      final page = duty.diary.find(_on(9))!.edited({
        DiaryPage.photoField: 'theirs',
      }, now: duty.now);
      duty.diary.receive({_on(9): page}, otherPhotos: {_on(9): 'mine'});
      unawaited(
        DiaryPageSheet.show(
          tester.element(find.byType(DutyRecordsView)),
          _on(9),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('이 기기의 사진'));
      expect(duty.diary.find(_on(9))!.photo, 'mine');
      expect(duty.diary.otherPhotos.value, isEmpty);
      expect(find.text('이 기기의 사진'), findsNothing);
      await end(tester);
    });
  });

  group('elsewhere', () {
    testWidgets('students have it on their calendar', (tester) async {
      final (server, _) = await turnedOn([3]);
      await open(
        tester,
        view: CustomCalendar(date: DateTime(2026, 12)),
        role: DutyRole.student,
        server: server,
        isWritten: false,
      );
      expect(findText('비밀번호를 넣으면 열려요'), findsOneWidget);
      await tap(tester, find.text('열기'));
      expect(find.byType(DiaryVaultSheet), findsOneWidget);
      await end(tester);
    });

    testWidgets('it is named where saving is explained', (tester) async {
      await open(tester, account: (now) => FakeDutyApi(now: now));
      unawaited(
        DutySyncSheet.show(tester.element(find.byType(DutyRecordsView))),
      );
      await tester.pumpAndSettle();
      expect(findText('일지도 다른 기기에서 보기'), findsOneWidget);
      expect(findText('근무 일지'), findsNWidgets(2));
      await duty.diaryLock.open();
      await turnOn(tester);
      expect(findText('일지는 잠가서 보관해요'), findsOneWidget);
      expect(findText('잠근 근무 일지'), findsOneWidget);
      await end(tester);
    });
  });

  group('the news', () {
    testWidgets('of two texts for one day leads to the page', (tester) async {
      final (server, pad) = await turnedOn([3, 9]);
      await open(tester, server: server, isWritten: false);
      final (:opening, trouble: _) = await duty.vault.tryToOpen(vaultPassword);
      await duty.vault.enter(opening!);
      await tester.pumpAndSettle();
      await wait(tester);
      await duty.diaryLock.open();
      pad.write(_on(9), '아이패드에서 고친 글');
      duty.diary.edit(_on(9), {'text': '폰에서 고친 글'});
      await pad.sync();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(findText('12월 9일 일지를 다른 기기에서 쓴 글과 이어 붙였어요'), findsOneWidget);
      await tap(tester, find.text('보기'));
      expect(find.byType(DiaryPageSheet), findsOneWidget);
      await wait(tester);

      // Whoever has that page before them needs no way there.
      pad.write(_on(9), '아이패드에서 또 고친 글');
      duty.diary.edit(_on(9), {'text': '폰에서 또 고친 글'});
      await pad.sync();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(findText('12월 9일 일지를 다른 기기에서 쓴 글과 이어 붙였어요'), findsOneWidget);
      expect(find.text('보기'), findsNothing);
      await end(tester);
    });

    testWidgets('that it is over, or locked from afar', (tester) async {
      await open(tester);
      await turnOn(tester);
      await duty.diaryLock.open();
      line.server.opened.remove(1);
      await duty.vault.heardOfLock();
      await tester.pumpAndSettle();
      expect(findTextContaining('다른 기기에서 일지를 잠갔어요'), findsOneWidget);
      // Everything is here, so that nothing else waits to be opened.
      expect(find.byType(SmallPage), findsOneWidget);
      expect(find.byType(SealedPage), findsNothing);
      expect(findText('비밀번호를 넣으면 이어져요'), findsOneWidget);
      await tap(tester, find.text('열기'));
      expect(find.byType(DiaryVaultSheet), findsOneWidget);
      await type(tester, '비밀번호', vaultPassword);
      await tap(tester, button('열기'));
      expect(findText('이제 이 기기의 일지도 이어져요'), findsOneWidget);
      await wait(tester);
      expect(duty.vault.status.value, DiaryVaultStatus.open);

      line.server.vault = null;
      await duty.vault.refresh();
      await tester.pumpAndSettle();
      expect(findTextContaining('다른 기기에서 그만 보기로 했어요'), findsOneWidget);
      expect(find.text('이 기기에만 저장돼요'), findsOneWidget);
      await end(tester);
    });
  });
}
