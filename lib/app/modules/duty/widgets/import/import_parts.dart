import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:flutter/material.dart';

/// Why looking for duties led nowhere, and what to do about it.
class ImportProblem extends StatelessWidget {
  const ImportProblem(this.text, {super.key, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
        decoration: BoxDecoration(
          color: duty.warnSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(icon, size: 20, color: duty.warnSurfaceInk),
            Expanded(
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: duty.warnSurfaceInk,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Leads back to what was read before.
class ResumeTile extends StatelessWidget {
  const ResumeTile({
    super.key,
    required this.title,
    required this.note,
    required this.onTap,
  });

  final String title;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SettingsCard(
    child: SettingsTile(
      icon: Icons.event_available_rounded,
      title: title,
      subtitle: note,
      trailing: const SettingsChevron(),
      onTap: onTap,
    ),
  );
}

/// Leads back to the duties that were read, which are there as long as the page
/// is.
class ImportResume extends StatelessWidget {
  const ImportResume({super.key, required this.import, required this.onTap});

  final DutyImport import;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final names = [for (final month in import.months) '${month.month.month}월'];
    final span = names.length == 1
        ? names.single
        : '${names.first}–${names.last}';
    return ResumeTile(
      title: switch (import.source) {
        ImportSource.captures => '읽어 둔 달력이 있어요',
        ImportSource.photo => '읽어 둔 근무표가 있어요',
        ImportSource.phone => '찾아 둔 근무가 있어요',
      },
      note: '$span · 이어서 확인해요',
      onTap: onTap,
    );
  }
}

/// An event as the phone's calendar shows it: its title, beside a line in the
/// colour of its calendar.
class NotePiece extends StatelessWidget {
  const NotePiece(this.title, {super.key, this.isDuty = true, this.size});

  final String title;

  /// Whether it stands for a duty.
  final bool isDuty;

  /// Null for as large as the title needs.
  final Size? size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size?.width,
      height: size?.height,
      constraints: size == null ? const BoxConstraints(minHeight: 30) : null,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: size == null ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: isDuty ? colors.accent : colors.border,
              child: const SizedBox(width: 3),
            ),
            Flexible(
              fit: size == null ? FlexFit.loose : FlexFit.tight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
                child: Center(
                  widthFactor: size == null ? 1 : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.2,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What there is to do, one after the other, each with a line on how.
class ImportSteps extends StatelessWidget {
  const ImportSteps(this.steps, {super.key});

  final List<(String title, String note)> steps;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      for (final (index, (title, note)) in steps.indexed)
        _Step(index + 1, title, note),
    ],
  );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.note);

  final int number;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 13,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.mutedSurface,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                Text(
                  AppUtils.keepWords(title),
                  semanticsLabel: title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.45,
                  ),
                ),
                Text(
                  AppUtils.keepWords(note),
                  semanticsLabel: note,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where else duties may be, for whoever came to the wrong one of the pages.
class ImportOtherWays extends StatelessWidget {
  const ImportOtherWays({
    super.key,
    required this.controller,
    required this.than,
  });

  final DutyImportController controller;

  /// What the page itself is for.
  final ImportSource than;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      if (than != ImportSource.photo)
        RecordLink(
          icon: Icons.document_scanner_outlined,
          title: '근무표 사진으로 넣기',
          note: '병동 근무표가 종이나 단톡방에 있다면',
          onTap: controller.usePhoto,
        ),
      if (than != ImportSource.captures)
        RecordLink(
          icon: Icons.photo_library_outlined,
          title: '캡처로 옮겨오기',
          note: '근무가 다른 달력 앱에 있다면',
          onTap: controller.usePictures,
        ),
      if (than != ImportSource.phone)
        RecordLink(
          icon: Icons.edit_calendar_rounded,
          title: '폰 캘린더에서 찾기',
          note: '근무를 폰에 있는 캘린더에 적어 뒀다면',
          onTap: controller.usePhone,
        ),
    ],
  );
}

/// Some days in a row, each with its duty under what it is called.
class ImportDays extends StatelessWidget {
  const ImportDays(this.days, {super.key});

  final List<(String name, DutyType? type)> days;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (final (name, type) in days)
        Column(
          spacing: 5,
          children: [
            Text(
              name,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            DutyTile(type, size: 36),
          ],
        ),
    ],
  );
}
