import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/documents/print_page.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_footer.dart';
import 'package:duty_it/app/modules/duty/widgets/share/year_paper.dart';
import 'package:duty_it/app/modules/duty/widgets/share/year_picture.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

/// Keeps a year of the roster or sends it to others: as a picture to show, or
/// as a sheet of paper with every day on it.
class ShareYearSheet extends StatefulWidget {
  const ShareYearSheet({super.key, required this.year});

  final int year;

  static Future<void> show(BuildContext context, {required int year}) =>
      ConditionSheet.show(context, (_) => ShareYearSheet(year: year));

  @override
  State<ShareYearSheet> createState() => _ShareYearSheetState();
}

class _ShareYearSheetState extends State<ShareYearSheet> {
  final _picture = GlobalKey();
  final _roster = Get.find<DutyStore>().roster.value;
  final _today = AppUtils.calendarDay(
    Get.find<DutySpaceController>().readNow(),
  );
  late final _year = DutyYearSummary.of(
    _roster,
    widget.year,
    monthlyOffDays: Get.find<DutyStore>().monthlyOffDays.value,
  );
  late final bool _canTellOvertime =
      _year.sum((month) => month.overtimeMinutes) > 0;

  var _kind = ShareKind.picture;
  bool _hasOvertime = false;

  /// Null until a page was asked for.
  PrintFonts? _fonts;

  @override
  void initState() {
    super.initState();
    unawaited(FriendService.current?.loadProfile());
  }

  Future<void> _pick(ShareKind kind) async {
    setState(() => _kind = kind);
    if (kind != ShareKind.document || _fonts != null) return;
    final fonts = await PrintFonts.load();
    if (mounted) setState(() => _fonts = fonts);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final name = FriendService.current?.profile.value?.name;
    final page = switch (_fonts) {
      final fonts? when _kind == ShareKind.document => YearPaper.of(
        _roster,
        _year,
        fonts: fonts,
        today: _today,
        name: name,
        hasOvertime: _hasOvertime,
      ),
      _ => null,
    };
    return ConditionSheet(
      title: '${widget.year}년 기록 보내기',
      note: '병원 이름 · 금액 제외',
      footer: switch (_kind) {
        ShareKind.picture => ShareFooter(
          kind: _kind,
          name: '듀잇 ${widget.year}년 기록.png',
          make: () => PictureSheet.draw(
            _picture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary,
          ),
        ),
        ShareKind.document => ShareFooter(
          kind: _kind,
          name: '듀잇 ${widget.year}년 기록.pdf',
          make: page == null ? null : () => page.toPdf(_fonts!),
        ),
      },
      children: [
        AppSegmentedControl<ShareKind>(
          segments: const [
            AppSegment(value: ShareKind.picture, label: '이미지'),
            AppSegment(value: ShareKind.document, label: 'PDF'),
          ],
          selected: _kind,
          onSelected: (kind) => unawaited(_pick(kind)),
        ),
        const SizedBox(height: 14),
        _preview(context, name: name, page: page),
        if (_canTellOvertime) ...[
          const SizedBox(height: 16),
          SettingsCard(
            child: SettingsToggleTile(
              icon: Icons.more_time_rounded,
              title: '초과 근무 담기',
              checked: _hasOvertime,
              onToggle: () async =>
                  setState(() => _hasOvertime = !_hasOvertime),
            ),
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  });

  Widget _preview(
    BuildContext context, {
    required String? name,
    required PrintPage? page,
  }) {
    // Both take the same room, so that what is below stays where it is.
    return SizedBox(
      height: math.min(440, MediaQuery.sizeOf(context).height * .46),
      child: Center(
        child: switch (_kind) {
          ShareKind.picture => SharePreview(
            spoken: '보낼 그림, ${widget.year}년 기록',
            child: RepaintBoundary(
              key: _picture,
              child: YearPicture(
                roster: _roster,
                year: _year,
                today: _today,
                name: name,
                hasOvertime: _hasOvertime,
              ),
            ),
          ),
          ShareKind.document =>
            page == null
                ? CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: context.colors.muted,
                  )
                : SharePreview(
                    spoken: '보낼 문서, ${widget.year}년 기록 A4 한 장',
                    child: SizedBox.fromSize(
                      size: page.size,
                      child: PrintPageView(page),
                    ),
                  ),
        },
      ),
    );
  }
}
