import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What goes on and what has to wait while the account cannot be reached.
class OutageSheet extends StatefulWidget {
  const OutageSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const OutageSheet());

  @override
  State<OutageSheet> createState() => _OutageSheetState();
}

class _OutageSheetState extends State<OutageSheet> {
  final _sync = DutySyncService.current!;
  bool _isTrying = false;
  bool _failed = false;

  /// What it is about, also while the sheet closes over a server that is back.
  late ServerOutage _outage;
  late final StreamSubscription<ServerOutage?> _changes;

  @override
  void initState() {
    super.initState();
    _outage = _sync.outage.value ?? const ServerOutage.offline();
    _changes = _sync.outage.listen((outage) {
      if (!mounted) return;
      if (outage != null) {
        setState(() => _outage = outage);
      } else if (ModalRoute.of(context)?.isCurrent ?? false) {
        // The snack bar tells the good news.
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  Future<void> _try() async {
    if (_isTrying) return;
    setState(() => _isTrying = true);
    await _sync.sync();
    if (!mounted) return;
    setState(() {
      _isTrying = false;
      _failed = _sync.outage.value != null;
    });
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final unsent = _sync.unsent.value;
    final colors = context.colors;
    final now = Get.find<DutySpaceController>().readNow();
    return ConditionSheet(
      title: DutySyncWords.outageTitle(_outage),
      note: _outage.isServer ? '내 기기 문제가 아니에요. 달력은 그대로 써요' : '달력은 그대로 볼 수 있어요',
      applyLabel: '다시 연결해 보기',
      isBusy: _isTrying,
      onApply: () => unawaited(_try()),
      children: [
        if (_outage.title case final title?)
          _Notice(
            title: title,
            note: _outage.until == null
                ? null
                : '${DutySyncWords.until(_outage.until!, now)} 끝낼 예정이에요',
          ),
        _Point(
          icon: Icons.check_rounded,
          color: DutyColors.of(context).ok,
          title: '근무표 보기와 고치기, 기록',
          note: '이 기기에 저장해 둔 것으로 움직여요',
        ),
        _Point(
          icon: Icons.schedule_rounded,
          color: colors.secondaryText,
          title: unsent > 0
              ? '바꾼 것 $unsent개는 연결되면 바로 보내요'
              : '지금 바꾸는 것은 연결되면 바로 보내요',
          note: '그때까지 이 기기에 그대로 있어요',
        ),
        _Point(
          icon: Icons.cloud_off_rounded,
          color: colors.muted,
          title: '새 행사와 채용 소식, 듀잇 AI는 쉬어요',
          note: _outage.isServer
              ? '서버가 돌아오면 다시 볼 수 있어요'
              : '인터넷이 연결되면 다시 볼 수 있어요',
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: _failed,
          child: Text(
            _failed && !_isTrying
                ? '아직 연결되지 않아요. 연결되면 알아서 보낼게요.'
                : '연결이 끊겨도 로그아웃되지 않아요.',
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
          ),
        ),
      ],
    );
  });
}

/// What we wrote about the trouble.
class _Notice extends StatelessWidget {
  const _Notice({required this.title, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppUtils.keepWords(title),
            semanticsLabel: title,
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
          if (note case final note?)
            Text(
              note,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                height: 1.5,
              ),
            ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({
    required this.icon,
    required this.color,
    required this.title,
    required this.note,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppUtils.keepWords(title),
                    semanticsLabel: title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(note),
                    semanticsLabel: note,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
