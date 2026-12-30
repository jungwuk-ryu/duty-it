import 'dart:async';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/sample_roster.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// What the guide has to show, one after the other.
enum GuideStep { paper, items, duties }

/// Shows somebody who comes to the calendar for the first time what they can
/// make of it: on their own calendar, which changes with every tap. It comes
/// once, leaves the tabs where they are, and is over as soon as something else
/// is begun.
class CalendarGuide extends GetxController {
  static CalendarGuide? get current =>
      Get.isRegistered<CalendarGuide>() ? Get.find<CalendarGuide>() : null;

  static bool get isOn => current?.step.value != null;

  final _store = Get.find<DutyStore>();
  final _space = Get.find<DutySpaceController>();
  final _decor = Get.find<DecorController>();

  /// Null while it is not there.
  final step = Rxn<GuideStep>();

  /// What it showed last, for as long as it takes to go away.
  GuideStep lastStep = GuideStep.paper;

  /// Duties are for those who work in shifts.
  List<GuideStep> get steps => [
    GuideStep.paper,
    GuideStep.items,
    if (_store.isNurse) GuideStep.duties,
  ];

  /// Has the page show the ways to bring a roster in.
  VoidCallback? leadToRoster;

  late final List<StreamSubscription<Object?>> _listening;
  Timer? _painting;

  @override
  void onInit() {
    super.onInit();
    DutyRole? role = _store.settings.value.role;
    _listening = [
      _space.isPainting.listen((on) {
        if (on) end();
      }),
      _decor.isOn.listen((on) {
        // The tools were put away, or taken up for real.
        if (on == (step.value == GuideStep.duties)) end();
      }),
      _decor.tool.listen((tool) {
        // A day was tapped while the papers were shown.
        if (step.value == GuideStep.paper && tool == DecorTool.item) {
          step.value = GuideStep.items;
        }
      }),
      _store.settings.listen((settings) {
        if (settings.role != role) end();
        role = settings.role;
      }),
      // It came in from the account meanwhile, or somebody began their own,
      // which must not stay under the sample.
      _store.roster.listen((roster) {
        if (step.value == GuideStep.duties || !FirstRosterCard.isFor(roster)) {
          end();
        }
      }),
    ];
  }

  @override
  void onClose() {
    _painting?.cancel();
    for (final subscription in _listening) {
      unawaited(subscription.cancel());
    }
    super.onClose();
  }

  /// Whether the calendar on screen is one somebody has just come to. One that
  /// is in use needs no guide.
  bool get isDue =>
      step.value == null &&
      !_store.wasGuided &&
      _decor.isOffered &&
      _decor.decor.isEmpty &&
      !_decor.isOn.value &&
      !_space.isPainting.value &&
      (!_store.isNurse ||
          FirstRosterCard.isFor(_store.roster.value) &&
              friendBesideMe() == null);

  /// Whether the account may still bring a calendar in, or asks which to keep.
  bool get mustWait => switch (DutySyncService.current?.status.value) {
    DutySyncStatus.saving || DutySyncStatus.undecided => true,
    _ => false,
  };

  void start() {
    _store.noteGuided();
    step.value = GuideStep.paper;
    _decor.start(tool: DecorTool.paper, day: _decor.today);
  }

  /// Goes on to what comes next, and ends after the last of it. With [moves]
  /// the duties come in one by one.
  void next({required bool moves}) {
    final steps = this.steps;
    final at = steps.indexOf(step.value ?? steps.last);
    switch (at + 1 < steps.length ? steps[at + 1] : null) {
      case GuideStep.items:
        step.value = GuideStep.items;
        _decor.take(DecorTool.item);
      case GuideStep.duties:
        step.value = GuideStep.duties;
        _decor.stop();
        _fill(moves: moves);
      case _:
        end();
    }
  }

  /// How long after the page has begun to turn to the next duty, and from one
  /// day to the next.
  static const _before = Duration(milliseconds: 320);
  static const _perDay = Duration(milliseconds: 26);

  void _fill({required bool moves}) {
    final sample = SampleRoster.around(_decor.today);
    if (!moves) {
      _space.sample.value = sample;
      return;
    }
    final month = _decor.month;
    final days = DutyRoster.daysOf(month).length;
    var filled = 0;
    void show() =>
        _space.sample.value = SampleRoster.upTo(sample, month, filled);
    show();
    _painting = Timer(_before, () {
      _painting = Timer.periodic(_perDay, (timer) {
        filled++;
        show();
        if (filled >= days) timer.cancel();
      });
    });
  }

  /// Everything is as it was, with what was chosen for the calendar on it.
  void end() {
    final last = step.value;
    if (last == null) return;
    lastStep = last;
    step.value = null;
    _painting?.cancel();
    _space.sample.value = null;
    if (last != GuideStep.duties) _decor.stop();
  }

  /// Ends where a roster of one's own begins.
  void bringIn() {
    end();
    leadToRoster?.call();
  }
}
