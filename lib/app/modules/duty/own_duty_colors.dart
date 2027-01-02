import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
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

/// Has everything under it wear the colors of the one whose phone it is. It is
/// there before their roster is, and when that gives way to somebody else's.
class OwnDutyColors extends StatefulWidget {
  const OwnDutyColors({super.key, required this.child}) : _isOff = false;

  /// Under it, each kind has the color it starts with.
  const OwnDutyColors.off({super.key, required this.child}) : _isOff = true;

  final Widget child;
  final bool _isOff;

  static OwnColors of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Own>()?.source._colors ??
      OwnColors.none;

  @override
  State<OwnDutyColors> createState() => _OwnDutyColorsState();
}

class _OwnDutyColorsState extends State<OwnDutyColors> {
  OwnColors _colors = OwnColors.none;
  Worker? _following;

  @override
  void initState() {
    super.initState();
    if (widget._isOff) return;
    DutyStore.latest.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    DutyStore.latest.removeListener(_follow);
    _following?.dispose();
    super.dispose();
  }

  void _follow() {
    _following?.dispose();
    final store = DutyStore.latest.value;
    _following = store == null
        ? null
        : ever(store.roster, (roster) => _wear(OwnColors.of(roster)));
    _wear(store == null ? OwnColors.none : OwnColors.of(store.roster.value));
  }

  void _wear(OwnColors colors) {
    if (colors == _colors) return;
    _colors = colors;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    // A roster comes with the page that is being built. What is built after it
    // has the colors right away, and the rest the next time.
    scheduler
      ..addPostFrameCallback((_) {
        if (mounted) setState(() {});
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) =>
      _Own(source: this, colors: _colors, child: widget.child);
}

class _Own extends InheritedWidget {
  const _Own({
    required this.source,
    required this.colors,
    required super.child,
  });

  final _OwnDutyColorsState source;

  /// Those of when it was built.
  final OwnColors colors;

  @override
  bool updateShouldNotify(_Own oldWidget) => colors != oldWidget.colors;
}
