import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/rest_together.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How many days off of the year were shared with which friend, up to today.
/// Nothing at all until every one of them is known.
class RestTogetherSection extends StatefulWidget {
  const RestTogetherSection({
    super.key,
    required this.year,
    required this.today,
  });

  final int year;
  final DateTime today;

  @override
  State<RestTogetherSection> createState() => _RestTogetherSectionState();
}

class _RestTogetherSectionState extends State<RestTogetherSection> {
  final _service = Get.find<FriendService>();
  final _store = Get.find<DutyStore>();
  late final StreamSubscription<FriendBook> _friends;
  bool _showsAll = false;

  /// So many stand there from the start.
  static const _first = 5;

  @override
  void initState() {
    super.initState();
    _look();
    // They may come in after the page.
    _friends = _service.book.listen((_) => _look());
  }

  /// Comes with every minute as well, so that an answer that did not come is
  /// asked for again.
  @override
  void didUpdateWidget(RestTogetherSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _look();
  }

  @override
  void dispose() {
    unawaited(_friends.cancel());
    super.dispose();
  }

  /// Asks for what is missing, which is nothing most of the time.
  void _look() => unawaited(_service.lookAtDaysOff(widget.year));

  @override
  Widget build(BuildContext context) => Obx(() {
    final daysOff = _service.daysOffIn(widget.year);
    final found = daysOff == null
        ? const <RestTogether>[]
        : RestTogether.inYear(
            widget.year,
            mine: _store.roster.value,
            until: widget.today,
            daysOff: daysOff,
          );
    return found.isEmpty ? const SizedBox.shrink() : _section(found);
  });

  Widget _section(List<RestTogether> found) {
    final most = [
      for (final one in found)
        if (one.days == found.first.days) one.friend.name,
    ];
    final beginnings = {for (final one in found) one.since};
    // A single one left over needs no button.
    final shown = _showsAll || found.length <= _first + 1
        ? found.length
        : _first;
    return RecordSection(
      title: '같이 쉰 날',
      aside: '나에게 근무를 보여 주는 친구만',
      children: [
        if (most.length < found.length) ...[
          RecordHeadline('${FriendWords.names(most)}과 가장 많이 쉬었어요'),
          const SizedBox(height: 6),
        ],
        for (final one in found.take(shown))
          _FriendRow(
            one,
            share: one.days / found.first.days,
            // Said once below where it is the same for all.
            tellsSince: beginnings.length > 1,
          ),
        if (shown < found.length)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: RecordButton(
                label: '${found.length - shown}명 더 보기',
                onTap: () => setState(() => _showsAll = true),
              ),
            ),
          ),
        if (_span(beginnings) case final span?) RecordNote(span, top: 8),
      ],
    );
  }

  /// Which days were counted, where that is not the whole year.
  String? _span(Set<DateTime?> beginnings) {
    final since = switch (beginnings.toList()) {
      [null] => null,
      [final since?] => '${since.month}월부터',
      _ => '친구가 된 달부터',
    };
    final until = widget.year == widget.today.year ? '오늘까지' : null;
    if (since == null && until == null) return null;
    return '${[?since, ?until].join(' ')} 셌어요';
  }
}

/// A friend over a bar for the days, which leads to the friend.
class _FriendRow extends StatelessWidget {
  const _FriendRow(this.one, {required this.share, required this.tellsSince});

  final RestTogether one;

  /// Against the friend with the most days.
  final double share;
  final bool tellsSince;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = one.friend.name;
    final since = switch (one.since) {
      final since? when tellsSince => '${since.month}월부터',
      _ => null,
    };
    void open() => unawaited(FriendSheet.show(context, one.friend.id));
    return Semantics(
      container: true,
      button: true,
      label: [name, ?since, '같이 쉰 날 ${one.days}일'].join(', '),
      hint: '한 달 근무 보기',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              FriendFace(name: name, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            spacing: 6,
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.text,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              if (since != null)
                                Text(
                                  since,
                                  style: TextStyle(
                                    color: colors.muted,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${one.days}일',
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.4,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    RecordBar(
                      share: share,
                      color: DutyColors.of(context).off.chart,
                      thickness: 8,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
