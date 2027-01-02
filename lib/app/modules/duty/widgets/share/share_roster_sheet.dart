import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/roster_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_footer.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

/// Sends the month that is on screen to others, or puts it among one's own
/// photos, as the picture that is shown.
class ShareRosterSheet extends StatefulWidget {
  const ShareRosterSheet({super.key, required this.month});

  final DateTime month;

  static Future<void> show(BuildContext context) {
    final month = Get.find<CalendarViewController>().currentDate;
    return ConditionSheet.show(
      context,
      (_) => ShareRosterSheet(month: DateTime.utc(month.year, month.month)),
    );
  }

  @override
  State<ShareRosterSheet> createState() => _ShareRosterSheetState();
}

class _ShareRosterSheetState extends State<ShareRosterSheet> {
  final _picture = GlobalKey();
  final _roster = Get.find<DutyStore>().roster.value;
  final _today = AppUtils.calendarDay(
    Get.find<DutySpaceController>().readNow(),
  );
  late final _decor = DecorController.current;
  late final bool _isDecorated =
      _decor != null && _decor.isOffered && !_decor.decor.isEmpty;

  /// As the calendar itself shows it right now.
  late bool _showsDecor = _isDecorated && !_decor!.isClean.value;
  bool _hidesPast = false;

  /// Whether there are duties in the month to be left out.
  late final bool _hasPast = DutyRoster.daysOf(widget.month)
      .any((day) => day.isBefore(_today) && _roster.typeOn(day) != null);
  late final bool _hasMore = DutyRoster.daysOf(widget.month)
      .any((day) => !day.isBefore(_today) && _roster.typeOn(day) != null);

  @override
  void initState() {
    super.initState();
    unawaited(FriendService.current?.loadProfile());
  }

  String get _name => '듀잇 ${widget.month.year}년 ${widget.month.month}월 근무.png';

  static bool get _hasLinks {
    final service = FriendService.current;
    return service != null &&
        service.isOffered.value &&
        service.links.isOpen.value;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final canHidePast = _hasPast && _hasMore;
    final options = [
      if (_isDecorated)
        SettingsToggleTile(
          icon: Icons.auto_awesome_rounded,
          title: '꾸민 것도 담기',
          checked: _showsDecor,
          onToggle: () async => setState(() => _showsDecor = !_showsDecor),
        ),
      if (canHidePast)
        SettingsToggleTile(
          icon: Icons.history_rounded,
          title: '지난 근무 빼기',
          checked: _hidesPast,
          onToggle: () async => setState(() => _hidesPast = !_hidesPast),
        ),
      if (_hasLinks)
        SettingsTile(
          icon: Icons.link_rounded,
          title: '링크로 보내기',
          subtitle: '고치면 링크에도 반영',
          trailing: Icon(Icons.chevron_right_rounded, color: colors.muted),
          onTap: () {
            final page = Navigator.of(context)..pop();
            unawaited(DutyLinkSheet.show(page.context));
          },
        ),
    ];
    return ConditionSheet(
      title: '근무표 보내기',
      note: '보이는 그대로',
      footer: ShareFooter(
        kind: ShareKind.picture,
        name: _name,
        make: () => PictureSheet.draw(
          _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary,
        ),
      ),
      children: [
        _preview(context),
        if (options.isNotEmpty) ...[
          const SizedBox(height: 16),
          SettingsCard(
            child: Column(
              children: [
                for (final (index, option) in options.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: SettingsTile.textInset,
                      color: colors.border,
                    ),
                  option,
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  });

  Widget _preview(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.min(440, MediaQuery.sizeOf(context).height * .48),
      ),
      child: SharePreview(
        spoken: '보낼 그림, ${widget.month.month}월 근무표',
        child: RepaintBoundary(
          key: _picture,
          child: RosterPicture(
            month: widget.month,
            roster: RosterPicture.duties(
              _roster,
              widget.month,
              from: _hidesPast ? _today : null,
            ),
            name: FriendService.current?.profile.value?.name,
            decor: _showsDecor ? _decor!.decor : null,
          ),
        ),
      ),
    ),
  );
}
