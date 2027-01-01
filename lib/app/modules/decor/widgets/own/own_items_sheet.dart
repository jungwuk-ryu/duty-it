import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_places.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_box.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The items somebody made, to throw some of them away. While a new one waits
/// for a place, that is what it is about.
class OwnItemsSheet extends StatefulWidget {
  const OwnItemsSheet({super.key, this.waiting});

  /// Gives back whether there is a place now for what is [waiting].
  static Future<bool?> show(BuildContext context, {String? waiting}) =>
      ConditionSheet.show<bool>(
        context,
        (_) => OwnItemsSheet(waiting: waiting),
      );

  /// What the new one is called.
  final String? waiting;

  @override
  State<OwnItemsSheet> createState() => _OwnItemsSheetState();
}

class _OwnItemsSheetState extends State<OwnItemsSheet> {
  final _book = Get.find<DecorBook>();

  /// The one that is to go, once somebody says so again.
  String? _asked;

  /// How many have to go before there is a place for another. More than one
  /// where 듀잇 플러스 is over, which takes nothing away.
  int get _tooMany => switch (PlusService.current?.itemSlots) {
    final slots? => max(0, _book.decor.value.own.length - slots + 1),
    null => 0,
  };

  void _delete(OwnItem item) {
    HapticFeedback.mediumImpact();
    _book
      ..deleteItem(item)
      // It said that there is no way back.
      ..forgetSteps();
    if (widget.waiting != null && _tooMany == 0) {
      return Navigator.of(context).pop(true);
    }
    setState(() => _asked = null);
  }

  void _make() {
    Navigator.of(context).pop();
    unawaited(makeItemForCalendar());
  }

  /// Goes back to what waits as soon as there is room for it.
  Future<void> _seePlus() async {
    final isThere = await PlusSheet.show(context, goesOn: true);
    if (isThere && mounted && _tooMany == 0) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = _book.decor.value.own.values.toList();
    final slots = PlusService.current?.itemSlots;
    final waiting = widget.waiting;
    final tooMany = _tooMany;
    final plus = tooMany == 0 || waiting == null ? null : PlusNow.current;
    final offered = plus != null && plus.isOffered ? plus.plan.itemSlots : 0;
    final isOffered = offered > items.length;
    return ConditionSheet(
      title: waiting == null
          ? '내 스티커'
          : tooMany == 0
          ? '이제 저장할 수 있어요'
          : '$slots칸이 다 찼어요',
      note: waiting != null
          ? '${tooMany > 1 ? '$tooMany개를' : '하나를'} 지우면 바로 '
                '‘$waiting’${KoreanParticle.object(waiting)} 저장해요'
          : slots == null
          ? '계정에 보관해요'
          : items.length > slots
          ? '${items.length}개 · 새로 만들 때만 $slots칸에 맞춰요'
          : '${items.length}/$slots칸 · 계정에 보관해요',
      applyLabel: waiting == null
          ? '사진으로 만들기'
          : isOffered
          ? '듀잇 플러스로 $offered칸 쓰기'
          : '저장하기',
      onApply: waiting == null
          ? _make
          : tooMany == 0
          ? () => Navigator.of(context).pop(true)
          : isOffered
          ? () => unawaited(_seePlus())
          : null,
      children: [
        for (final item in items)
          _Row(
            item,
            key: ValueKey(item.id),
            days: _book.daysWith(item),
            isOnlyHere: _book.isOnlyHere(item),
            isAsked: item.id == _asked,
            delete: waiting != null && tooMany < 2 ? '지우고 저장' : '지우기',
            onAsk: () => setState(() => _asked = item.id),
            onKeep: () => setState(() => _asked = null),
            onDelete: () => _delete(item),
          ),
        if (items.isEmpty) const RecordNote('아직 만든 스티커가 없어요', top: 0),
        if (isOffered) RecordNote('듀잇 플러스는 ${plus!.perMonth}이고 언제든 해지해요'),
        // One that is paid for and on its way is no longer offered.
        if (waiting == null || !isOffered && plus?.hold != null)
          const PlusBox(margin: EdgeInsets.only(top: 10)),
        const SizedBox(height: 4),
      ],
    );
  });
}

class _Row extends StatelessWidget {
  const _Row(
    this.item, {
    super.key,
    required this.days,
    required this.isOnlyHere,
    required this.isAsked,
    required this.delete,
    required this.onAsk,
    required this.onKeep,
    required this.onDelete,
  });

  final OwnItem item;

  /// How many it stands on.
  final int days;
  final bool isOnlyHere;
  final bool isAsked;
  final String delete;
  final VoidCallback onAsk;
  final VoidCallback onKeep;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = item.name;
    final (title, note) = isAsked
        ? (
            '‘$name’${KoreanParticle.object(name)} 지울까요?',
            days == 0 ? '되돌릴 수 없어요' : '붙인 $days곳에서도 떼어져요. 되돌릴 수 없어요',
          )
        : (
            name,
            [
              ?item.look?.label,
              if (days > 0) '$days곳에 붙임',
              if (isOnlyHere) '이 기기에만 있어요',
            ].join(' · '),
          );
    return AppAnimatedSize(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 13,
              children: [
                SizedBox(
                  width: 52,
                  child: OwnPlace(item, color: colors.mutedSurface),
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: isAsked,
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                          if (note.isNotEmpty)
                            Text(
                              note,
                              style: TextStyle(
                                color: colors.secondaryText,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!isAsked)
                  IconButton(
                    onPressed: onAsk,
                    tooltip: '$name 지우기',
                    icon: const Icon(Icons.delete_outline_rounded, size: 22),
                    color: colors.secondaryText,
                  ),
              ],
            ),
            if (isAsked)
              TwoButtons(
                quiet: '두기',
                onQuiet: onKeep,
                main: delete,
                onMain: onDelete,
              ),
          ],
        ),
      ),
    );
  }
}
