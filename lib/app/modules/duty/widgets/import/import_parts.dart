import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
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

/// Leads back to what was read before, which is there as long as the page is.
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
    return SettingsCard(
      child: SettingsTile(
        icon: Icons.event_available_rounded,
        title: import.isFromPhone ? '찾아 둔 근무가 있어요' : '읽어 둔 달력이 있어요',
        subtitle: '$span · 이어서 확인해요',
        trailing: const SettingsChevron(),
        onTap: onTap,
      ),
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
