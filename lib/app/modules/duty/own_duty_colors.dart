import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The names of the colors somebody gave the duties everyone has, by what
/// those stand for.
@immutable
class OwnColors {
  const OwnColors(this._names);

  OwnColors.of(DutyRoster roster)
    : _names = {
        for (final type in DutyType.builtIn)
          if (type.isBasic)
            if (roster.types[type.id]?.color case final name?) type.kind: name,
      };

  static const none = OwnColors({});

  final Map<DutyKind, String> _names;

  bool get isEmpty => _names.isEmpty;

  String? operator [](DutyKind kind) => _names[kind];

  @override
  bool operator ==(Object other) =>
      other is OwnColors && mapEquals(other._names, _names);

  @override
  int get hashCode => Object.hashAllUnordered([
    for (final MapEntry(:key, :value) in _names.entries)
      Object.hash(key, value),
  ]);
}

/// Has everything under it wear the colors of the one whose phone it is.
class OwnDutyColors extends StatelessWidget {
  const OwnDutyColors({super.key, required this.child}) : _isOff = false;

  /// Under it, each kind has the color it starts with.
  const OwnDutyColors.off({super.key, required this.child}) : _isOff = true;

  final Widget child;
  final bool _isOff;

  static OwnColors of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Own>()?.colors ??
      OwnColors.none;

  @override
  Widget build(BuildContext context) {
    if (_isOff) return _Own(colors: OwnColors.none, child: child);
    final store = Get.find<DutyStore>();
    return Obx(
      () => _Own(colors: OwnColors.of(store.roster.value), child: child),
    );
  }
}

class _Own extends InheritedWidget {
  const _Own({required this.colors, required super.child});

  final OwnColors colors;

  @override
  bool updateShouldNotify(_Own oldWidget) => colors != oldWidget.colors;
}
