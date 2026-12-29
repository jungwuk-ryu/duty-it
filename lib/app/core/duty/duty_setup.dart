import 'package:flutter/foundation.dart';

/// What is worth setting up once a roster is in, in the order it is offered.
enum SetupStep { records, alarm, widget, appointments, friends }

/// How far somebody has come with that on this phone.
@immutable
class DutySetup {
  const DutySetup({
    this.done = const {},
    this.putOff = const {},
    this.isOver = false,
  });

  factory DutySetup.fromValue(Map<String, dynamic> value) {
    Set<SetupStep> steps(String key) => {
      if (value[key] case final List<dynamic> names)
        for (final step in SetupStep.values)
          if (names.contains(step.name)) step,
    };
    return DutySetup(
      done: steps('done'),
      putOff: steps('putOff'),
      isOver: value['isOver'] == true,
    );
  }

  /// Done once is done, whatever is turned off again later.
  final Set<SetupStep> done;
  final Set<SetupStep> putOff;

  /// The last of it was seen to, or all of it sent away.
  final bool isOver;

  DutySetup withDone(Iterable<SetupStep> steps) =>
      DutySetup(done: {...done, ...steps}, putOff: putOff, isOver: isOver);

  DutySetup without(SetupStep step) =>
      DutySetup(done: done, putOff: {...putOff, step}, isOver: isOver);

  DutySetup get over => DutySetup(done: done, putOff: putOff, isOver: true);

  Map<String, dynamic> toValue() => {
    'done': [for (final step in done) step.name],
    'putOff': [for (final step in putOff) step.name],
    'isOver': isOver,
  };
}
