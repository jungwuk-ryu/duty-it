import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/share/roster_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/pictures/photo_album.dart';
import 'package:duty_it/app/services/shared_file.dart';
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
  static const _album = PhotoAlbum();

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
  bool _canAdd = true;
  bool _isBusy = false;

  /// Whether there are duties in the month to be left out.
  late final bool _hasPast = DutyRoster.daysOf(widget.month)
      .any((day) => day.isBefore(_today) && _roster.typeOn(day) != null);
  late final bool _hasMore = DutyRoster.daysOf(widget.month)
      .any((day) => !day.isBefore(_today) && _roster.typeOn(day) != null);

  @override
  void initState() {
    super.initState();
    unawaited(FriendService.current?.loadProfile());
    unawaited(
      _album.canAdd.then((canAdd) {
        if (mounted) setState(() => _canAdd = canAdd);
      }),
    );
  }

  String get _name => '듀잇 ${widget.month.year}년 ${widget.month.month}월 근무.png';

  /// Does something with the picture, and says [otherwise] where it did not
  /// work.
  Future<void> _run(
    Future<bool> Function(RenderRepaintBoundary picture) act, {
    required String otherwise,
  }) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    var isDone = false;
    try {
      isDone = await act(
        _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary,
      );
    } catch (error, stack) {
      unawaited(
        reportError('Roster picture failed (${error.runtimeType})', stack),
      );
    }
    if (mounted) setState(() => _isBusy = false);
    if (!isDone) AppUtils.showSnackBar(otherwise);
  }

  Future<void> _save() => _run((picture) async {
    final isSaved = await _album.add(
      await RosterPicture.draw(picture),
      name: _name,
    );
    if (isSaved) AppUtils.showSnackBar('사진에 저장했어요');
    return isSaved;
  }, otherwise: '사진에 저장하지 못했어요. 설정에서 사진 권한을 확인해 주세요');

  Future<void> _send(BuildContext button) => _run((picture) async {
    final box = button.findRenderObject()! as RenderBox;
    await SharedFile.send(
      await RosterPicture.draw(picture),
      name: _name,
      type: 'image/png',
      origin: box.localToGlobal(Offset.zero) & box.size,
    );
    return true;
  }, otherwise: '공유 화면을 열지 못했어요. 다시 해 주세요');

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
          subtitle: '근무를 고치면 링크에서도 바뀌어요',
          trailing: Icon(Icons.chevron_right_rounded, color: colors.muted),
          onTap: () {
            final page = Navigator.of(context)..pop();
            unawaited(DutyLinkSheet.show(page.context));
          },
        ),
    ];
    return ConditionSheet(
      title: '근무표 보내기',
      note: '보이는 그대로 담겨요',
      footer: Builder(
        builder: (context) {
          final send = _isBusy ? null : () => unawaited(_send(context));
          // Whoever it is sent with may still save it.
          if (!_canAdd) {
            return WideButton(label: '보내기', isMain: true, onTap: send);
          }
          return TwoButtons(
            quiet: '이미지 저장',
            onQuiet: _isBusy ? null : () => unawaited(_save()),
            main: '보내기',
            onMain: send,
          );
        },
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

  Widget _preview(BuildContext context) {
    const shape = BorderRadius.all(Radius.circular(18));
    return Semantics(
      image: true,
      label: '보낼 그림, ${widget.month.month}월 근무표',
      excludeSemantics: true,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.min(440, MediaQuery.sizeOf(context).height * .48),
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: context.colors.border),
            ),
            child: ClipRRect(
              borderRadius: shape,
              child: FittedBox(
                child: IgnorePointer(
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
            ),
          ),
        ),
      ),
    );
  }
}
