import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shows a month of the ward once it is there, and sees to it that it comes.
class WardMonthGate extends StatefulWidget {
  const WardMonthGate({super.key, required this.month, required this.builder});

  /// Its first day.
  final DateTime month;
  final Widget Function(BuildContext context, WardRoster roster) builder;

  @override
  State<WardMonthGate> createState() => _WardMonthGateState();
}

class _WardMonthGateState extends State<WardMonthGate> {
  final _keeper = Get.find<FriendService>().ward;
  final _store = Get.find<DutyStore>();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WardMonthGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month) _load();
  }

  Future<void> _load() async {
    final month = widget.month;
    _isLoading = true;
    await _keeper.loadMonth(month);
    if (mounted && month == widget.month) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final WardMonthGate(:month) = widget;
    final roster = _keeper.rosters.value[month];
    // What I change in my calendar holds here at once.
    final mine = SharedRoster.of(
      _store.roster.value,
      from: month,
      to: DateTime.utc(month.year, month.month + 1, 0),
    );
    if (roster != null) {
      final me = _keeper.ward?.me.id ?? 0;
      return widget.builder(context, roster.withMine(me, mine.asSeen));
    }
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    return Row(
      children: [
        Expanded(
          child: RecordNote('${widget.month.month}월 근무표를 불러오지 못했어요.', top: 0),
        ),
        TextButton(
          onPressed: () => setState(() => unawaited(_load())),
          style: TextButton.styleFrom(foregroundColor: context.colors.text),
          child: const Text('다시 시도'),
        ),
      ],
    );
  });
}
