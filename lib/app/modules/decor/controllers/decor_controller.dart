import 'dart:async';

import 'package:duty_it/app/core/decor/d_day_count.dart';
import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// What the calendar is decorated with next.
enum DecorTool {
  item('스티커'),
  tape('테이프'),
  text('글씨'),
  dDay('디데이'),
  paper('속지');

  const DecorTool(this.label);

  final String label;
}

/// How the calendar is being decorated: with what, and on which day. What it
/// is decorated with already is the [DecorBook]'s.
class DecorController extends GetxController {
  static DecorController? get current =>
      Get.isRegistered<DecorController>() ? Get.find<DecorController>() : null;

  final DecorBook book = Get.find<DecorBook>();
  final DutyStore _store = Get.find<DutyStore>();
  final DutySpaceController _space = Get.find<DutySpaceController>();
  CalendarViewController get _calendar => Get.find<CalendarViewController>();

  final isOn = false.obs;
  final tool = DecorTool.item.obs;

  /// The items to choose from; null for those that go with the day.
  final pack = Rxn<DecorPack>();

  /// What is written goes above the month rather than on the day.
  final writesTitle = false.obs;

  /// Of the field for that title.
  final titleFocus = FocusNode(debugLabel: 'title of the month');

  /// Whether the papers to choose from are the moving scenes; null until
  /// somebody looks at the others.
  final _showsScenes = Rxn<bool>();

  /// What came of the last thing done, in place of what is chosen.
  final news = RxnString();

  /// The item that was made just now, while it waits for its day.
  final _waiting = RxnString();
  DecorItem? get waiting => decor.own[_waiting.value];

  final _isSorting = false.obs;

  /// Whether the items somebody made are laid out to be put in order, or to be
  /// thrown away.
  bool get isSorting => _isSorting.value && isOn.value && offersOwnItems;

  /// Whatever was said, or waits, is over with the next thing done.
  void _moveOn() {
    news.value = null;
    _waiting.value = null;
  }

  /// Shows the calendar as it is without anything on it. Only until the app
  /// is closed: nobody is to wonder where it all went.
  final isClean = false.obs;

  StreamSubscription<bool>? _paintings;

  @override
  void onInit() {
    super.onInit();
    // There is one brush at a time.
    _paintings = _space.isPainting.listen((isPainting) {
      if (isPainting) stop();
    });
  }

  @override
  void onClose() {
    unawaited(_paintings?.cancel());
    _months.close();
    titleFocus.dispose();
    super.onClose();
  }

  Decor get decor => book.decor.value;

  /// The days are those of a roster.
  bool get isNurse => _store.isNurse;

  /// Until somebody says what they do, their calendar stays as it was.
  bool get isOffered => _store.settings.value.role != null;

  DateTime get today => AppUtils.calendarDay(_space.readNow());

  /// The month on screen, and the day of it that is decorated.
  DateTime get month => _calendar.currentDate;
  DateTime get day => _calendar.selectedDayIn(month);

  bool isInMonth(DateTime day) =>
      day.year == month.year && day.month == month.month;

  /// Whether the calendar shows what is on it. A friend's days, or the brush,
  /// need its room.
  bool get isShown =>
      isOffered &&
      (isOn.value ||
          !isClean.value &&
              !(isNurse &&
                  (_space.isPainting.value || friendBesideMe() != null)));

  // ---------- The mode ----------

  /// Starts with [day], or with the one that is chosen in the calendar.
  void start({DecorTool tool = DecorTool.item, DateTime? day}) {
    _space.stopPainting();
    // A friend's days take the place of what is on mine.
    FriendService.current?.layBeside(null);
    isClean.value = false;
    book.forgetSteps();
    pack.value = null;
    writesTitle.value = false;
    _showsScenes.value = null;
    _isSorting.value = false;
    _moveOn();
    this.tool.value = tool;
    isOn.value = true;
    _calendar.showDay(day ?? this.day, animate: false);
  }

  void stop() {
    if (!isOn.value) return;
    isOn.value = false;
    book.forgetSteps();
    _months.close();
  }

  /// Goes one step out: from the items somebody made to the tools, and from
  /// those to the calendar.
  void goBack() => isSorting ? stopSorting() : stop();

  /// Ends the mode with something done. Returns whether to offer an account,
  /// which would show it on other phones as well.
  bool finish() {
    final hasChanged = book.canUndo;
    stop();
    return hasChanged &&
        DutySyncService.current?.status.value == DutySyncStatus.phoneOnly &&
        book.takeAccountOffer();
  }

  /// What is worked on, and what there is to know about it. In a wide window
  /// one [picksUp] what to put on the days.
  ({String title, String note}) headline({bool picksUp = false}) {
    final whole = '${month.month}월 전체';
    final onDay = DutyWords.dateWithWeekday(day);
    final (title, note) = switch (tool.value) {
      DecorTool.item when isSorting => (DecorPack.own.label, _ownNote),
      DecorTool.item => (
        onDay,
        switch (item) {
          final item? => '${item.name} · 끌어서 옮기기',
          null when picksUp => '끌어서 날짜에 붙이기',
          null => '달력에서 날짜 누르기',
        },
      ),
      DecorTool.tape => (
        onDay,
        switch (tape?.tape) {
          final tape? => '${tape.pattern!.label} 테이프 ${tape.days}일',
          null => '테이프를 붙일 날',
        },
      ),
      DecorTool.text when writesTitle.value => (whole, '달력 맨 위 제목'),
      DecorTool.text => (onDay, '그날 아래에 적기'),
      DecorTool.dDay => switch (dDay) {
        final dDay? => (
          DutyWords.dateWithWeekday(dDay.date),
          countOf(dDay).summary,
        ),
        null => (tool.value.label, '달력에서 셀 날 누르기'),
      },
      DecorTool.paper => (whole, '달력 전체 배경'),
    };
    return (title: title, note: news.value ?? note);
  }

  String get _ownNote {
    final items = decor.own.values;
    final slots = PlusService.current?.itemSlots;
    if (items.any(book.isOnlyHere)) return '구름 표시는 이 기기에만 있는 것';
    if (slots != null && items.length > slots) {
      return '새로 만들 때만 $slots칸 제한';
    }
    return items.length > 1 ? '끌어서 순서 바꾸기' : '계정에 보관';
  }

  void take(DecorTool next) {
    _moveOn();
    _isSorting.value = false;
    tool.value = next;
    HapticFeedback.selectionClick();
  }

  /// Goes to work on [day]. An item that waits for its day stands there then,
  /// unless another one does.
  void choose(DateTime day) {
    final waiting = this.waiting;
    _moveOn();
    _isSorting.value = false;
    HapticFeedback.selectionClick();
    switch (tool.value) {
      case DecorTool.dDay:
        countTo(day);
      case DecorTool.paper:
        tool.value = DecorTool.item;
      case DecorTool.text:
        writesTitle.value = false;
      case DecorTool.item when waiting != null && itemOn(day) == null:
        _standNew(waiting, on: day);
      case DecorTool.item || DecorTool.tape:
    }
    _calendar.showDay(day);
  }

  /// Goes to work on the day so many [days] on. What is on the days stays
  /// there, and so does an item that waits for one to be tapped.
  void step(int days) {
    if (waiting == null) _moveOn();
    HapticFeedback.selectionClick();
    // Of the day that was chosen last: its month may still be sliding in.
    _calendar.showDay(DutyRoster.dayAfter(_calendar.selectedDay, days));
  }

  /// Goes to work on the tape that starts on [day].
  void chooseTape(DateTime day) {
    if (tool.value != DecorTool.text) tool.value = DecorTool.tape;
    choose(day);
  }

  /// Goes to work on the title of the month, ready to be typed: whoever taps
  /// on it has something else to say.
  void chooseTitle() {
    if (isOn.value) {
      take(DecorTool.text);
    } else {
      start(tool: DecorTool.text);
    }
    writesTitle.value = true;
    // Waits for the field, which comes with the tray.
    titleFocus.requestFocus();
  }

  void undo() => _step(book.undo);
  void redo() => _step(book.redo);

  void _step(VoidCallback step) {
    _moveOn();
    HapticFeedback.selectionClick();
    step();
  }

  // ---------- What goes with a day ----------

  /// The months the mode looks into. Whoever asks outside of it brings their
  /// own.
  final _months = MonthsInUse();

  DecorIdeas get ideas => ideasFrom(_months);

  DecorIdeas ideasFrom(MonthsInUse months) => DecorIdeas(
    roster: isNurse ? _store.roster.value : null,
    plansOn: months.plansOn,
    friendOffOn: _friendOffOn,
  );

  /// How the living items are on [day].
  ItemPose poseOn(DateTime day, {MonthsInUse? months}) => isNurse
      ? ItemPoses.onRoster(day, _store.roster.value)
      : ItemPoses.onPlans(day, (months ?? _months).plansOn);

  /// A friend who has all of [day] to themselves, as I do.
  String? _friendOffOn(DateTime day) {
    final service = FriendService.current;
    if (service == null || !service.isOffered.value) return null;
    bool isFree(SharedRoster roster) =>
        roster.freedomOn(day).time?.isWholeDay ?? false;
    final mine = SharedRoster.of(
      _store.roster.value,
      from: DutyRoster.dayAfter(day, -1),
      to: DutyRoster.dayAfter(day),
    );
    if (!isFree(mine)) return null;
    final book = service.book.value;
    for (final friend in book.friends) {
      if (!friend.sharesWithMe.hidesRoster &&
          isFree(book.rosterOf(friend.id))) {
        return friend.name;
      }
    }
    return null;
  }

  // ---------- Items ----------

  DecorItem? itemOn(DateTime day) => decor.itemOn(day);
  DecorItem? get item => itemOn(day);

  /// Whether [item] is the one on the day, unless another waits for its own.
  bool isPicked(DecorItem item) => item == (waiting ?? this.item);

  /// Puts [next] on the day, or on another one. The one that stands there
  /// already goes.
  void putItem(DecorItem next, {DateTime? on}) {
    final day = on ?? this.day;
    _stand(decor.items[day] == next.id ? null : next, on: day);
  }

  /// Has [next] stand on the [day] it was carried to, and goes to work there.
  void dropItem(DecorItem next, DateTime day) {
    _stand(next, on: day);
    _calendar.selectDay(day);
  }

  void _stand(DecorItem? next, {required DateTime on}) {
    _moveOn();
    // It is to be seen where it was put.
    isClean.value = false;
    HapticFeedback.selectionClick();
    if (decor.items[on] != next?.id) book.putItem(on, next?.id);
  }

  /// Whether there is a place for items made of photos: where the server has
  /// one for them, or where some are here already.
  bool get offersOwnItems =>
      PlusService.current?.plans.value != null || decor.own.isNotEmpty;

  /// Has the item [id], made just now, stand on the day. One that is there
  /// already stays, and the new one waits for another day.
  void takeOwnItem(String id) {
    final item = decor.own[id];
    if (item == null) return;
    if (!isOn.value) start();
    tool.value = DecorTool.item;
    pack.value = DecorPack.own;
    _isSorting.value = false;
    if (this.item == null) {
      _standNew(item, on: day);
    } else {
      _waiting.value = id;
      news.value = '빈 날을 누르면 붙어요';
    }
  }

  void _standNew(DecorItem item, {required DateTime on}) {
    _stand(item, on: on);
    news.value = '만든 스티커를 붙였어요';
  }

  void startSorting() {
    _moveOn();
    HapticFeedback.selectionClick();
    _isSorting.value = true;
  }

  void stopSorting() {
    _moveOn();
    _isSorting.value = false;
  }

  void orderOwnItems(List<String> ids) {
    if (listEquals(ids, [...decor.own.keys])) return;
    _moveOn();
    book.orderItems(ids);
  }

  /// Whether one that is thrown away could have its place back. The account
  /// makes no new ones beyond the places there are.
  bool get canOwnItemsReturn => switch (PlusService.current?.itemSlots) {
    final slots? => decor.own.length <= slots,
    null => true,
  };

  /// Throws [item] away, which can be taken back wherever it
  /// [canOwnItemsReturn].
  void deleteOwnItem(OwnItem item) {
    final days = book.daysWith(item);
    final canReturn = canOwnItemsReturn;
    _moveOn();
    HapticFeedback.mediumImpact();
    book.deleteItem(item);
    if (!canReturn) book.forgetSteps();
    news.value = days == 0 ? '지웠어요' : '지웠어요 · $days곳에서도 뗐어요';
  }

  /// Has the item of [from] stand on [to], and follows it there.
  void moveItem(DateTime from, DateTime to) {
    if (from == to) return;
    _moveOn();
    HapticFeedback.selectionClick();
    book.moveItem(from, to);
    _calendar.selectDay(to);
  }

  /// Puts on the month whatever goes with its days.
  void putIdeas() {
    final ideas = this.ideas.forMonth(month, decor);
    final items = ideas.items.length;
    final tapes = ideas.tapes.length;
    HapticFeedback.selectionClick();
    book.putIdeas(ideas);
    final put = [if (items > 0) '스티커 $items개', if (tapes > 0) '테이프 $tapes개'];
    _moveOn();
    news.value = put.isEmpty ? '더 붙일 추천이 없어요' : '${put.join('와 ')}를 붙였어요';
  }

  // ---------- Tapes and words ----------

  /// The tape over the day, unless it is one that cannot be shown.
  TapeAt? get tape => switch (decor.tapeOver(day)) {
    final at? when at.tape.pattern != null => at,
    _ => null,
  };

  /// Gives the tape over the day another [pattern], or puts one on from there.
  void putTape(TapePattern pattern) {
    _moveOn();
    HapticFeedback.selectionClick();
    final at = tape;
    book.putTape(
      at?.start ?? day,
      at?.tape.copyWith(pattern: pattern) ??
          DecorTape(
            patternCode: pattern.name,
            days: pattern == TapePattern.ink ? 1 : ideas.tapeLength(day, decor),
          ),
    );
  }

  /// Puts a tape of [pattern] on from the [day] it was carried to. One that is
  /// there already takes the pattern on.
  void dropTape(TapePattern pattern, DateTime day) {
    _calendar.selectDay(day);
    putTape(pattern);
  }

  bool canStretchTape(int days) {
    final at = tape;
    if (at == null) return false;
    final next = at.tape.days + days;
    return next >= 1 && next <= decor.roomFrom(at.start);
  }

  void stretchTape(int days) {
    final at = tape;
    if (at == null || !canStretchTape(days)) return;
    HapticFeedback.selectionClick();
    book.putTape(at.start, at.tape.copyWith(days: at.tape.days + days));
  }

  void takeTapeOff() {
    if (tape case final at?) {
      HapticFeedback.selectionClick();
      book.putTape(at.start, null);
    }
  }

  /// Writes on the tape over the day. Without one the words stand for
  /// themselves, and go once there are none.
  void writeOnDay(String text) {
    final at = tape;
    if (at == null) {
      if (text.isEmpty) return;
      book.putTape(
        day,
        DecorTape(patternCode: TapePattern.ink.name, days: 1, text: text),
        writing: true,
      );
      return;
    }
    book.putTape(
      at.start,
      text.isEmpty && at.tape.isMemo ? null : at.tape.copyWith(text: text),
      writing: true,
    );
  }

  void writeTitle(String text) => book.setTitle(
    month,
    text.isEmpty
        ? null
        : MonthTitle(
            text,
            pattern: decor.titleOf(month)?.pattern ?? TapePattern.check,
          ),
    writing: true,
  );

  void putTitlePattern(TapePattern pattern) {
    if (decor.titleOf(month) case final title?) {
      HapticFeedback.selectionClick();
      book.setTitle(month, MonthTitle(title.text, pattern: pattern));
    }
  }

  // ---------- The day counted down to ----------

  /// Unless it is over.
  DDay? get dDay => switch (decor.dDay) {
    final dDay? when !dDay.date.isBefore(today) => dDay,
    _ => null,
  };

  /// Whether there is anything to show of it, or a place to be shown for it.
  bool get hasDDay =>
      isOffered && (dDay != null || isOn.value && tool.value == DecorTool.dDay);

  DDayCount countOf(DDay dDay, {MonthsInUse? months}) => isNurse
      ? DDayCount.onRoster(
          dDay,
          now: _space.readNow(),
          roster: _store.roster.value,
        )
      : DDayCount.onPlans(
          dDay,
          now: _space.readNow(),
          deadlinesOn: (day) => (months ?? _months)
              .plansOn(day)
              .where((plan) => plan.kind == PlanKind.deadline)
              .length,
        );

  /// What it is called; its date where it has no name.
  static String nameOf(DDay dDay) =>
      dDay.name.isEmpty ? DutyWords.date(dDay.date) : dDay.name;

  /// What there is on [day] to call it by.
  String nameFor(DateTime day, {MonthsInUse? months}) {
    final MonthsInUse(:plansFrom, :plansOn) = months ?? _months;
    final plan = plansFrom(day).firstOrNull ?? plansOn(day).firstOrNull;
    return shortenToFit(
      plan?.title ?? KoreanHolidays.nameOf(day) ?? '',
      (name) => name.characters.length <= DDay.maxName,
    );
  }

  /// How many days are offered to count to.
  static const _mostPicks = 8;

  /// The next days on which something begins, until the end of the next month.
  List<DateTime> picksFrom([MonthsInUse? months]) {
    final plansFrom = (months ?? _months).plansFrom;
    final today = this.today;
    final last = DateTime.utc(today.year, today.month + 2, 0);
    final days = <DateTime>[];
    for (
      var day = today;
      !day.isAfter(last) && days.length < _mostPicks;
      day = DutyRoster.dayAfter(day)
    ) {
      if (plansFrom(day).isNotEmpty) days.add(day);
    }
    if (dDay case final dDay? when !days.contains(dDay.date)) {
      days
        ..add(dDay.date)
        ..sort();
    }
    return days;
  }

  /// Counts down to [day] from now on. What is beside it stays.
  void countTo(DateTime day, {MonthsInUse? months}) {
    if (day.isBefore(today)) {
      news.value = '지난 날은 셀 수 없어요';
      return;
    }
    final before = dDay;
    if (before?.date == day) return;
    book.setDDay(
      DDay(
        date: day,
        name: nameFor(day, months: months),
        image: before?.image,
        sticker: before?.sticker,
      ),
    );
  }

  void pickDDay(DateTime day, {MonthsInUse? months}) {
    _moveOn();
    isClean.value = false;
    HapticFeedback.selectionClick();
    countTo(day, months: months);
  }

  void nameDDay(String name) {
    if (dDay case final dDay?) {
      book.setDDay(dDay.copyWith(name: name), writing: true);
    }
  }

  /// What stands beside it in place of a photo.
  DecorItem? get dDayItem => decor.itemById(dDay?.sticker);

  /// Has [item] stand beside it, in place of a photo. Takes it away if it is
  /// there already.
  void putBesideDDay(DecorItem item) {
    if (dDay case final dDay?) {
      _moveOn();
      HapticFeedback.selectionClick();
      book.setDDay(
        dDay.beside(sticker: dDay.sticker == item.id ? null : item.id),
      );
    }
  }

  void clearBesideDDay() {
    if (dDay case final dDay?) {
      _moveOn();
      HapticFeedback.selectionClick();
      book.setDDay(dDay.beside());
    }
  }

  void stopCounting() {
    _moveOn();
    HapticFeedback.selectionClick();
    book.setDDay(null);
  }

  // ---------- The paper ----------

  bool get showsScenes => _showsScenes.value ?? decor.paper is! PlainPaper;
  set showsScenes(bool value) => _showsScenes.value = value;

  void putPaper(DecorPaper? paper) {
    _moveOn();
    HapticFeedback.selectionClick();
    book.setPaper(paper);
  }
}
