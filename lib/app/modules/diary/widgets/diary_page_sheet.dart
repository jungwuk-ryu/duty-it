import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_item_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/paper_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/photo_line.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/diary/controllers/diary_photo_controller.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/practice_form_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/two_photos.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/warning_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// A page of the diary to read and to write, with what can be put on it. The
/// pages beside it are one tap away.
class DiaryPageSheet extends StatefulWidget {
  const DiaryPageSheet({super.key, required this.at});

  final DiaryDay at;

  /// Opens the page of a day, once the diary is unlocked.
  static Future<void> show(BuildContext context, DiaryDay at) async {
    if (DiaryLock.current case final lock?) {
      if (!await lock.open() || !context.mounted) return;
    }
    await ConditionSheet.show<void>(context, (_) => DiaryPageSheet(at: at));
  }

  /// Whether the page of a day is before somebody already.
  static bool isShowing(DiaryDay at) =>
      _DiaryPageSheetState._shown.any((each) => each._at == at);

  @override
  State<DiaryPageSheet> createState() => _DiaryPageSheetState();
}

class _DiaryPageSheetState extends State<DiaryPageSheet> {
  final DiaryBook _book = Get.find();
  final DutyStore _store = Get.find();
  final DutySpaceController _space = Get.find();
  final _photo = DiaryPhotoController.instance;
  final DiaryLock? _lock = DiaryLock.current;

  static const _margin = 20.0;

  static final _shown = <_DiaryPageSheetState>{};

  late DiaryDay _at = widget.at;
  final _paper = GlobalKey();

  /// Whether the page before was an earlier one.
  bool _goesOn = true;

  /// The page as it was before it was thrown away.
  DiaryPage? _removed;

  /// It locks again while the app is left. Whoever comes back to an open page
  /// wants to go on with it.
  late final Worker? _asking = switch (_lock) {
    final lock? => ever(lock.isOpen, (isOpen) {
      if (!isOpen) unawaited(lock.open());
    }),
    null => null,
  };

  @override
  void initState() {
    super.initState();
    _asking;
    _shown.add(this);
  }

  @override
  void dispose() {
    _shown.remove(this);
    _asking?.dispose();
    // What came of the last photo is not to stand here another time.
    _photo.forget();
    super.dispose();
  }

  void _go(DateTime day) {
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    _photo.forget();
    setState(() {
      _goesOn = day.isAfter(_at.day);
      _at = (role: _at.role, day: day);
      _removed = null;
    });
    if (_paper.currentContext case final context?) {
      Scrollable.maybeOf(context, axis: Axis.vertical)?.position.jumpTo(0);
    }
  }

  void _remove(DiaryPage page) {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.mediumImpact();
    _book.remove(page.at);
    setState(() => _removed = page);
  }

  void _bringBack(DiaryPage page) {
    HapticFeedback.selectionClick();
    _book.put(page);
    setState(() => _removed = null);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (_lock case final lock? when lock.isLocked) {
      return LockedSheet(lock, title: _at.role.title);
    }
    final now = _space.readNow();
    final roster = _store.roster.value;
    final own = DecorBook.current?.decor.value.own.values;
    _book.photos.revision.value;
    final kept = _book.find(_at);
    final page = kept ?? DiaryPage.blank(_at.role, _at.day);
    final days = _book.daysOf(_at.role, now: now);
    final before = days.where((day) => day.isBefore(_at.day)).lastOrNull;
    final after = days.where((day) => day.isAfter(_at.day)).firstOrNull;
    final pose = DiaryItem.poseOn(_at, roster);
    final item = DiaryItem.of(page);
    final vault = DiaryVault.current;
    final other = _book.otherPhotos.value[_at];
    final isHandedIn = _at.role == DiaryRole.student && page.hasWords;
    void close() => Navigator.of(context).pop();
    return ConditionSheet(
      title: _at.role.title,
      note: VaultWords.placeOf(vault?.placeOf(_at)),
      reachesEdges: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _step(Icons.chevron_left_rounded, '앞 장', before),
          _step(Icons.chevron_right_rounded, '다음 장', after),
        ],
      ),
      footer: isHandedIn
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TwoButtons(
                quiet: '학교 양식',
                onQuiet: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  unawaited(PracticeFormSheet.show(context, _at.day));
                },
                main: '다 썼어요',
                onMain: close,
              ),
            )
          : null,
      onApply: isHandedIn ? null : close,
      applyLabel: kept == null ? '닫기' : '다 썼어요',
      children: [
        if (vault?.refusalOf(_at) case final refusal?)
          WarningCard(
            title: '계정에는 보내지 못했어요',
            note: refusal,
            margin: const EdgeInsets.fromLTRB(_margin, 0, _margin, 8),
          ),
        Padding(
          key: _paper,
          padding: const EdgeInsets.fromLTRB(_margin, 4, _margin, 4),
          child: _Swipes(
            onSwipe: (goesOn) {
              if (goesOn ? after : before case final day?) _go(day);
            },
            child: _PageTurn(
              goesOn: _goesOn,
              child: WhileInSight(
                key: ValueKey(_at),
                child: DiaryPaper(page, book: _book, roster: roster, now: now),
              ),
            ),
          ),
        ),
        _Group(
          title: '스티커',
          child: ChoiceRow(
            key: ValueKey(('items', _at)),
            label: '스티커',
            margin: _margin,
            children: [
              if (DecorController.current?.offersOwnItems ?? false)
                MakeItemCell(onTap: () => unawaited(_makeItem())),
              for (final each in _items(own ?? const []))
                ItemCell(
                  each,
                  pose: pose,
                  isOn: each == item,
                  onTap: () => _choose(
                    DiaryPage.itemField,
                    each == DecorItem.kong ? null : each.id,
                  ),
                ),
            ],
          ),
        ),
        _Group(
          title: '사진',
          child: other == null
              ? PhotoLine(
                  photo: _photo,
                  hasPhoto: page.photo != null,
                  picture: _picture(page.photo),
                  invitation: '사진 한 장을 액자로 세워요',
                  note: '액자에 넣은 사진',
                  onPick: () => _photo.pickFor(_at),
                  onTakeOff: () => _photo.takeOff(_at),
                  margin: _margin,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _margin),
                  child: TwoPhotos(
                    mine: _picture(other),
                    theirs: _picture(page.photo),
                    onChosen: ({required isMine}) {
                      HapticFeedback.selectionClick();
                      _book.choosePhoto(_at, takesOther: isMine);
                    },
                  ),
                ),
        ),
        _Group(
          title: '속지',
          child: ChoiceRow(
            label: '속지',
            margin: _margin,
            children: [
              for (final paper in DiaryPage.papers)
                PaperCell(
                  name: paper.label,
                  isOn: paper == page.paper,
                  onTap: () => _choose(
                    DiaryPage.paperField,
                    paper == DiaryPage.papers.first ? null : paper.code,
                  ),
                  picture: CustomPaint(
                    painter: PaperPainter(
                      paper,
                      isNight: Theme.of(context).brightness == Brightness.dark,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(_margin, 6, _margin, 0),
          child: RecordNote(
            '환자 이름, 병실 호수, 등록번호처럼 누구인지 알 수 있는 건 적지 않는 게 좋아요. '
            '그래 보이는 글은 바로 짚어 드려요.',
          ),
        ),
        if (_removed case final removed? when kept == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TrayLine(
              margin: _margin,
              children: [
                const Expanded(child: TrayNote('이 장을 지웠어요')),
                TrayAction(label: '되돌리기', onTap: () => _bringBack(removed)),
              ],
            ),
          )
        else if (kept != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TrayLine(
              margin: _margin,
              children: [
                TrayAction(label: '이 장 지우기', onTap: () => _remove(kept)),
              ],
            ),
          ),
      ],
    );
  });

  /// Null until the photo is there, which may still be on its way.
  Widget? _picture(String? hash) {
    final photo = hash == null ? null : _book.photos.find(hash);
    return photo == null ? null : OwnImage(photo, fit: BoxFit.cover);
  }

  void _choose(String field, String? value) {
    HapticFeedback.selectionClick();
    _book.edit(_at, {field: value});
  }

  /// What is made from here stands on this page.
  Future<void> _makeItem() async {
    final at = _at;
    if (await makeOwnItem() case final id?) {
      _book.edit(at, {DiaryPage.itemField: id});
    }
  }

  Widget _step(IconData icon, String label, DateTime? day) => StepButton(
    icon: icon,
    label: day == null ? label : '$label, ${DutyWords.date(day)}',
    onTap: day == null ? null : () => _go(day),
  );

  /// What there is to stand on a page: what everybody likes, one's own, and
  /// what goes with the work and the season.
  static Iterable<DecorItem> _items(Iterable<DecorItem> own) => {
    DecorItem.kong,
    DecorItem.heart,
    DecorItem.star,
    DecorItem.moon,
    DecorItem.coffee,
    DecorItem.book,
    ...own,
    ...DecorItem.of(DecorPack.nursing),
    ...DecorItem.of(DecorPack.winter),
  };
}

/// Notices a finger that runs sideways over a page. It only looks on: most of
/// a page are fields, and those take such a gesture for themselves although
/// they do nothing with it.
class _Swipes extends StatefulWidget {
  const _Swipes({required this.onSwipe, required this.child});

  /// Told whether it goes on to what comes after.
  final ValueChanged<bool> onSwipe;
  final Widget child;

  @override
  State<_Swipes> createState() => _SwipesState();
}

class _SwipesState extends State<_Swipes> {
  int? _finger;
  Offset _from = Offset.zero;
  VelocityTracker? _speed;

  /// While somebody writes, a finger moves the cursor.
  static bool get _isWriting =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  void _down(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (_finger != null || _isWriting) {
      // Two fingers are no swipe.
      _finger = null;
      return;
    }
    _finger = event.pointer;
    _from = event.position;
    _speed = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _finger) return;
    _speed!.addPosition(event.timeStamp, event.position);
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _finger) return;
    _finger = null;
    final way = event.position - _from;
    final speed = _speed!.getVelocity().pixelsPerSecond.dx;
    if (way.dx.abs() < 40 || way.dx.abs() < way.dy.abs() * 2) return;
    // One that turns back in the end was thought better of.
    if (speed.abs() < 240 || speed.sign != way.dx.sign) return;
    widget.onSwipe(speed < 0);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: (_) => _finger = null,
    child: widget.child,
  );
}

/// What else goes on a page.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _DiaryPageSheetState._margin,
          ),
          child: Text(
            title,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// The next page comes in from its side.
class _PageTurn extends StatelessWidget {
  const _PageTurn({required this.goesOn, required this.child});

  final bool goesOn;

  /// With a key of the page.
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: DuoMotion.durationOf(context),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) {
      final isNew = child.key == this.child.key;
      final side = isNew == goesOn ? .16 : -.16;
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: Offset(side, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );
    },
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [
        for (final each in previous)
          // It neither takes room nor can be written on any more.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ExcludeSemantics(child: IgnorePointer(child: each)),
          ),
        ?current,
      ],
    ),
    child: child,
  );
}
