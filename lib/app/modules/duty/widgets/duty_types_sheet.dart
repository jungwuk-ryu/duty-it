import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_type_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The duties the ward has, each a tap away from being changed.
class DutyTypesSheet extends StatelessWidget {
  const DutyTypesSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const DutyTypesSheet());

  static const _groups = [
    ('근무', {DutyKind.day, DutyKind.evening, DutyKind.night}),
    ('교육', {DutyKind.education}),
    ('쉬는 날', {DutyKind.off}),
    ('휴가', {DutyKind.leave}),
    ('대기', {DutyKind.call}),
  ];

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final roster = store.roster.value;
      final all = roster.types.values.toList()..sort(DutyType.compare);
      // Letters days have that this phone was never told about.
      final unknown = {
        for (final type in all)
          if (type.kind == DutyKind.unknown) type.id: type,
        for (final day in roster.days.keys)
          if (roster.typeOn(day) case final type?
              when type.kind == DutyKind.unknown)
            type.id: type,
      }.values;
      final live = [
        for (final type in all)
          if (!type.archived && type.kind != DutyKind.unknown) type,
      ];
      return ConditionSheet(
        title: '근무 종류',
        note: '병동 근무표에 적힌 글자 그대로',
        applyLabel: '근무 종류 추가',
        onApply: () => unawaited(DutyTypeSheet.create(context)),
        children: [
          if (unknown.isNotEmpty)
            _Group(
              '무슨 근무인지 알려주세요',
              unknown,
              about: (type) => '근무표에 ${roster.countOf(type.id)}칸',
            ),
          for (final (title, kinds) in _groups)
            _Group(title, live.where((type) => kinds.contains(type.kind))),
          _Group('더는 안 쓰는 근무', all.where((type) => type.archived)),
        ],
      );
    });
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.types, {this.about = DutyWords.about});

  final String title;
  final Iterable<DutyType> types;
  final String Function(DutyType type) about;

  @override
  Widget build(BuildContext context) {
    if (types.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.6,
              ),
            ),
          ),
          for (final type in types) _TypeRow(type, about(type)),
        ],
      ),
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow(this.type, this.about);

  final DutyType type;
  final String about;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // What everyone starts with can only be put away.
    final isOwn = !type.isBuiltIn && type.kind != DutyKind.unknown;
    final row = MergeSemantics(
      child: Semantics(
        button: true,
        child: SettingsInkWell(
          onTap: () => unawaited(DutyTypeSheet.edit(context, type)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                DutyTile(type, size: 42),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        type.name,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        about,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isOwn) const SettingsChevron(),
              ],
            ),
          ),
        ),
      ),
    );
    if (!isOwn) return row;
    return Row(
      children: [
        Expanded(child: row),
        IconButton(
          tooltip: '${type.name} 지우기',
          onPressed: () => unawaited(DutyTypeSheet.delete(context, type)),
          icon: const Icon(Icons.delete_outline_rounded, size: 22),
          color: colors.secondaryText,
          // Its sign stands where the others have theirs.
          padding: EdgeInsets.zero,
          alignment: AlignmentDirectional.centerEnd,
        ),
      ],
    );
  }
}
