import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/utils/event_actions.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/widgets/device_calendar_save.dart';
import 'package:duty_it/app/widgets/duit_glass_menu.dart';
import 'package:duty_it/app/widgets/duit_detail_actions_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

enum _EventAction { copy, share, bookmark, calendar }

class EventActionsMenu extends StatefulWidget {
  final Event event;
  final bool bookmarkBusy;
  final Future<void> Function() onBookmarkTap;

  const EventActionsMenu({
    super.key,
    required this.event,
    required this.bookmarkBusy,
    required this.onBookmarkTap,
  });

  @override
  State<EventActionsMenu> createState() => _EventActionsMenuState();
}

class _EventActionsMenuState extends State<EventActionsMenu> {
  bool _calendarBusy = false;
  bool _shareBusy = false;

  void _message(String text, {SnackBarAction? action}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: action == null ? 3 : 6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DuitDetailActionsMenu(
      tooltip: '행사 더보기',
      items: [
        _item(_EventAction.copy, Icons.link_rounded, '링크 복사'),
        _item(
          _EventAction.share,
          Icons.ios_share_rounded,
          '공유',
          enabled: !_shareBusy,
        ),
        _item(
          _EventAction.bookmark,
          widget.event.isBookmarked
              ? Icons.bookmark_rounded
              : Icons.bookmark_border_rounded,
          widget.event.isBookmarked ? '북마크 해제' : '북마크',
          enabled: !widget.bookmarkBusy,
        ),
        // 행사 기간이 없는 행사(공모전·서포터즈)는 저장할 일시가 없다.
        if (widget.event.hasEventPeriod)
          _item(
            _EventAction.calendar,
            Icons.event_available_outlined,
            _calendarBusy ? '캘린더 확인 중…' : '캘린더에 추가',
            enabled: !_calendarBusy,
          ),
      ],
    );
  }

  Future<void> _select(_EventAction action) async {
    if (!mounted) return;
    switch (action) {
      case _EventAction.copy:
        await _copyLink();
      case _EventAction.share:
        await _share();
      case _EventAction.bookmark:
        await widget.onBookmarkTap();
      case _EventAction.calendar:
        await _addToCalendar();
    }
  }

  Widget _item(
    _EventAction action,
    IconData icon,
    String label, {
    bool enabled = true,
  }) => DuitGlassMenuItem(
    label: label,
    leadingIcon: Icon(icon, size: 20),
    onPressed: enabled ? () => _select(action) : null,
  );

  Future<void> _copyLink() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: eventShareUrl(widget.event.id)),
      );
      if (mounted) _message('행사 링크를 복사했어요.');
    } catch (_) {
      if (mounted) _message('링크를 복사하지 못했어요. 다시 시도해 주세요.');
    }
  }

  Future<void> _share() async {
    if (_shareBusy) return;
    setState(() => _shareBusy = true);
    try {
      final box = context.findRenderObject() as RenderBox?;
      await Share.share(
        '${widget.event.title}\n${eventShareUrl(widget.event.id)}',
        subject: widget.event.title,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      if (mounted) _message('공유 화면을 열지 못했어요. 링크 복사를 이용해 주세요.');
    } finally {
      if (mounted) setState(() => _shareBusy = false);
    }
  }

  BuildContext get _overlayContext =>
      Navigator.of(context, rootNavigator: true).context;

  Offset? get _modalAnchor {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(box.size.center(Offset.zero))
        : null;
  }

  Future<void> _addToCalendar() async {
    if (_calendarBusy) return;
    final event = widget.event;
    final draft = EventCalendarDraft.fromEvent(event);
    if (draft == null) {
      _message('행사 일시가 없어 캘린더에 추가할 수 없어요.');
      return;
    }
    setState(() => _calendarBusy = true);
    try {
      final result = await DeviceCalendarSave.save(
        _overlayContext,
        id: event.id.toString(),
        draft: draft,
        anchor: _modalAnchor,
        stillThere: () => mounted,
      );
      if (!mounted) return;
      switch (result.outcome) {
        case DeviceCalendarOutcome.saved:
          _showSaved(result.eventId!, created: true);
        case DeviceCalendarOutcome.alreadySaved:
          _showSaved(result.eventId!, created: false);
        case DeviceCalendarOutcome.failed:
          _message('캘린더에 저장하지 못했어요. 권한과 캘린더를 확인해 주세요.');
        case DeviceCalendarOutcome.declined:
          break;
      }
    } finally {
      if (mounted) setState(() => _calendarBusy = false);
    }
  }

  void _showSaved(String eventId, {required bool created}) {
    _message(
      created ? '기기 캘린더에 추가했어요.' : '이미 캘린더에 추가된 행사예요.',
      action: SnackBarAction(
        label: '보기',
        textColor: AppColors.white,
        onPressed: () async {
          try {
            await Get.find<CalendarService>().showEventModal(eventId);
          } catch (_) {
            if (mounted) _message('저장된 일정은 기기 캘린더 앱에서 확인해 주세요.');
          }
        },
      ),
    );
  }
}
