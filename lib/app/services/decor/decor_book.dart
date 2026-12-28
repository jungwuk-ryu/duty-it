import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:get/get.dart';

/// What records held, or are to hold: null for one that is not there.
typedef _Values = Map<DutyRecordKey, Map<String, dynamic>?>;

/// The calendar as somebody decorated it, and the way back from each change.
///
/// Like the roster, it is made of records: here at once, with or without an
/// account, and on its other phones as well.
class DecorBook extends GetxService {
  DecorBook({required this._store});

  static DecorBook? get current =>
      Get.isRegistered<DecorBook>() ? Get.find<DecorBook>() : null;

  final DutyStore _store;

  final decor = const Decor().obs;

  /// Whether the scenes behind the calendar move on this phone.
  final scenesMove = true.obs;
  static const _scenesMoveKey = 'local/scenesMove';

  /// What each change replaced, the last one last.
  final _done = <({_Values before, Object? writing})>[].obs;
  final _undone = <_Values>[].obs;

  /// More than anyone takes back one at a time.
  static const _maxSteps = 30;

  Worker? _changes;

  @override
  void onInit() {
    super.onInit();
    scenesMove.value = _store.box.read<bool>(_scenesMoveKey) ?? true;
    _read();
    _changes = ever(_store.revision, (_) => _read());
  }

  @override
  void onClose() {
    _changes?.dispose();
    super.onClose();
  }

  void _read() {
    final records = _store.records;
    final next = Decor.fromValues(
      days: records.valuesOf(DutyCollection.decorDays),
      months: records.valuesOf(DutyCollection.decorMonths),
      settings: records.find(DutyCollection.decorSettings, _main)?.value,
      dDay: records.find(DutyCollection.dDays, _main)?.value,
    );
    // Every duty painted comes by here too.
    if (next != decor.value) decor.value = next;
  }

  static const _main = 'main';
  static const DutyRecordKey _settings = (
    collection: DutyCollection.decorSettings,
    key: _main,
  );

  /// The account takes no settings without a say on the handwriting.
  static const _firstSettings = {'handwriting': true};

  static const DutyRecordKey _dDay = (
    collection: DutyCollection.dDays,
    key: _main,
  );

  static DutyRecordKey _dayKey(DateTime day) =>
      (collection: DutyCollection.decorDays, key: AppUtils.formatIsoDate(day));

  // ---------- Items ----------

  /// Stands an item on [day], or takes it away.
  void putItem(DateTime day, String? id) => _change({
    _dayKey(day): {'sticker': id},
  });

  /// Has the item of [from] on another day. One that is there already takes
  /// its place.
  void moveItem(DateTime from, DateTime to) {
    final items = decor.value.items;
    if (from == to || items[from] == null) return;
    _change({
      _dayKey(to): {'sticker': items[from]},
      _dayKey(from): {'sticker': items[to]},
    });
  }

  // ---------- Tapes ----------

  /// Puts a tape on from [day] on, in place of the one that starts there, or
  /// takes that off. With [writing], one change after another makes a single
  /// step back.
  void putTape(DateTime day, DecorTape? tape, {bool writing = false}) =>
      _change({
        _dayKey(day): Decor.tapeValue(
          tape?.copyWith(days: math.min(tape.days, decor.value.roomFrom(day))),
        ),
      }, writing: writing ? ('tape', day) : null);

  void setTitle(DateTime month, MonthTitle? title, {bool writing = false}) =>
      _change({
        (
          collection: DutyCollection.decorMonths,
          key: ServerValue.writeMonth(month),
        ): Decor.titleValue(
          title,
        ),
      }, writing: writing ? ('title', month) : null);

  /// Puts all of [ideas] on the calendar at once.
  void putIdeas(MonthIdeas ideas) => _change({
    for (final day in {...ideas.items.keys, ...ideas.tapes.keys})
      _dayKey(day): {
        if (ideas.items[day] case final item?) 'sticker': item.id,
        if (ideas.tapes[day] case final tape?) ...Decor.tapeValue(tape),
      },
  });

  // ---------- The paper ----------

  void setPaper(DecorPaper? paper) => _set({'paper': paper?.code});

  /// Has a scene by day or by night whatever the phone is set to; null has it
  /// go with the phone.
  void setAlwaysNight(bool? isAlwaysNight) =>
      _set({'paperLight': Decor.lightValue(isAlwaysNight)});

  void _set(Map<String, dynamic> fields) => _change({_settings: fields});

  /// A choice for this phone, which its battery pays for.
  void saveScenesMove(bool move) {
    scenesMove.value = move;
    unawaited(_store.box.write(_scenesMoveKey, move).catchError((_) {}));
  }

  static const _toldKey = 'local/decorAccountTold';

  /// Whether to say now that an account would show all of this on other phones
  /// as well. Once is enough.
  bool takeAccountOffer() {
    if (_store.box.read<bool>(_toldKey) ?? false) return false;
    unawaited(_store.box.write(_toldKey, true).catchError((_) {}));
    return true;
  }

  // ---------- The day counted down to ----------

  void setDDay(DDay? dDay, {bool writing = false}) => _change({
    _dDay: dDay == null ? null : Decor.dDayValue(dDay),
  }, writing: writing ? 'dDay' : null);

  // ---------- Steps back ----------

  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  void _change(_Values values, {Object? writing}) {
    final before = _write(values);
    if (before.isEmpty) return;
    _undone.clear();
    if (writing != null && _done.lastOrNull?.writing == writing) return;
    _done.add((before: before, writing: writing));
    if (_done.length > _maxSteps) _done.removeAt(0);
  }

  void undo() {
    if (_done.isEmpty) return;
    _undone.add(_write(_done.removeLast().before));
  }

  void redo() {
    if (_undone.isEmpty) return;
    _done.add((before: _write(_undone.removeLast()), writing: null));
  }

  /// What was done so far stays.
  void forgetSteps() {
    _done.clear();
    _undone.clear();
  }

  /// Sets the fields of the records, or takes the records away. Returns what
  /// those that changed held before, all of it.
  _Values _write(_Values values) {
    final before = <DutyRecordKey, Map<String, dynamic>?>{};
    _store.edit((records) {
      for (final MapEntry(key: at, :value) in values.entries) {
        final (:collection, :key) = at;
        final was = records.find(collection, key)?.value;
        if (value == null) {
          if (was == null) continue;
          records.delete(collection, key);
        } else if (!records.edit(
          collection,
          key,
          value,
          initial: at == _settings ? _firstSettings : const {},
        )) {
          continue;
        }
        before[at] = was == null
            ? null
            : {for (final field in collection.fields) field: null, ...was};
      }
      return before.isNotEmpty;
    });
    return before;
  }
}
