import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/random_id.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:get/get.dart';

/// What records held, or are to hold: null for one that is not there.
typedef _Values = Map<DutyRecordKey, Map<String, dynamic>?>;

/// The calendar as somebody decorated it, and the way back from each change.
///
/// Like the roster, it is made of records: here at once, with or without an
/// account, and on its other phones as well.
class DecorBook extends GetxService {
  DecorBook({required this._store, this._pictures, this._now = DateTime.now});

  static DecorBook? get current =>
      Get.isRegistered<DecorBook>() ? Get.find<DecorBook>() : null;

  final DutyStore _store;
  final PrivatePictures? _pictures;
  final DateTime Function() _now;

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
    _changes = everAll([_store.revision, ?_pictures?.revision], (_) => _read());
    if (_store.isReadable) unawaited(_pictures?.keepOnly(_named));
  }

  /// The pictures that something here is seen by.
  Set<String> get _named => {
    for (final collection in const [
      DutyCollection.myItems,
      DutyCollection.dDays,
    ])
      for (final value in _store.records.valuesOf(collection).values)
        if (value[DutyCollection.image] case final String hash) hash,
  };

  @override
  void onClose() {
    _changes?.dispose();
    super.onClose();
  }

  void _read() {
    final records = _store.records;
    final next = Decor.fromValues(
      days: records.valuesOf(DutyCollection.decorDays),
      own: records.valuesOf(DutyCollection.myItems),
      pictureOf: (hash) => _pictures?.find(hash),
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

  // ---------- Items made of photos ----------

  /// Keeps [file], the picture of an item somebody made, and returns the item's
  /// id. It stands nowhere yet. Throws where the phone has no room for it.
  Future<String> addItem(
    Uint8List file, {
    required String name,
    required OwnLook look,
  }) async {
    final image = await _pictures!.keep(file);
    final id = 'my${randomId(12)}';
    final item = OwnItem(
      id: id,
      name: name,
      look: look,
      image: image,
      // Before all others, also those of a phone whose clock is ahead.
      madeAt: math.max(
        _now().millisecondsSinceEpoch,
        (decor.value.own.values.firstOrNull?.madeAt ?? 0) + 1,
      ),
    );
    _store.edit((records) {
      records.create(DutyCollection.myItems, id, item.toValue());
      return true;
    });
    _letGo();
    return id;
  }

  /// Has no step back lead to an item that was thrown away: the new one may
  /// have taken its place.
  void _letGo() {
    final last = _done.lastIndexWhere(
      (step) => step.before.keys.any(
        (at) =>
            at.collection == DutyCollection.myItems &&
            !decor.value.own.containsKey(at.key),
      ),
    );
    _done.removeRange(0, last + 1);
  }

  /// How many days [item] stands on.
  int daysWith(OwnItem item) =>
      decor.value.items.values.where((id) => id == item.id).length;

  /// Whether the account does not take [item], as where there is no place left
  /// for it.
  bool isOnlyHere(OwnItem item) =>
      _store.records.isTurnedDown(DutyCollection.myItems, item.id);

  static DutyRecordKey _itemKey(String id) =>
      (collection: DutyCollection.myItems, key: id);

  /// The file of a picture that is in use. Null while this phone has none.
  Future<Uint8List?> fileOf(String image) async => _pictures?.fileOf(image);

  /// Throws [item] away, and off the days it stands on or beside.
  void deleteItem(OwnItem item) => _change({
    if (decor.value.dDay case final dDay? when dDay.sticker == item.id)
      _dDay: Decor.dDayValue(dDay.beside()),
    for (final MapEntry(key: day, value: id) in decor.value.items.entries)
      if (id == item.id) _dayKey(day): const {'sticker': null},
    _itemKey(item.id): null,
  });

  /// Has the items stand in the order of [ids]. The account goes by when they
  /// were made, so it is those times that change places.
  void orderItems(List<String> ids) {
    final own = decor.value.own;
    final known = ids.where(own.containsKey).toList();
    final times = [for (final id in known) own[id]!.madeAt]..sort();
    for (var i = 1; i < times.length; i++) {
      // Of one moment, neither would come first.
      times[i] = math.max(times[i], times[i - 1] + 1);
    }
    _change({
      for (final (index, id) in known.reversed.indexed)
        _itemKey(id): {'madeAt': times[index]},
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

  /// Has [file] beside the day. Throws where the phone has no room for it.
  Future<void> setDDayPicture(Uint8List file) async {
    final image = await _pictures!.keep(file);
    if (decor.value.dDay case final dDay?) {
      setDDay(dDay.beside(image: image));
    }
  }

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
