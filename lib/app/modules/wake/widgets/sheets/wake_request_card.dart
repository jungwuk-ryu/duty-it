import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/help_words.dart';
import 'package:duty_it/app/services/wake/contact_picker.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/phone_row.dart';
import 'package:duty_it/app/widgets/undo_snack.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Somebody who asks me to call them when they do not get up: the two answers
/// to it, then where to call them, and the button for it on the mornings they
/// stay silent.
class WakeRequestCard extends StatefulWidget {
  const WakeRequestCard(
    this.request, {
    super.key,
    required this.contact,
    required this.now,
    required this.onAccepted,
    this.onLeft,
    this.margin = const EdgeInsets.fromLTRB(16, 10, 16, 0),
  });

  final WakeRequest request;

  /// Where to call them, null while it was not put down.
  final WakeContact? contact;

  /// By the clock in Korea.
  final DateTime now;

  /// Goes on after a yes.
  final VoidCallback onAccepted;

  /// Goes on after a no.
  final VoidCallback? onLeft;
  final EdgeInsets margin;

  @override
  State<WakeRequestCard> createState() => _WakeRequestCardState();
}

class _WakeRequestCardState extends State<WakeRequestCard> {
  final _help = WakeHelp.current!;
  final _number = TextEditingController();
  bool _isTyping = false;
  bool _isAnswering = false;

  WakeRequest get _request => widget.request;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_isAnswering) return;
    _isAnswering = true;
    final failure = await _help.accept(_request);
    _isAnswering = false;
    if (failure != null) {
      // Whether they took it back or are no friend any more is not told.
      return AppUtils.showSnackBar(
        failure == HelpFailure.gone
            ? '이미 없어진 부탁이에요'
            : '답을 보내지 못했어요. 잠시 뒤 다시 해 주세요',
      );
    }
    unawaited(HapticFeedback.mediumImpact());
    if (mounted) widget.onAccepted();
  }

  void _leave() {
    final request = _request;
    _help.decline(request);
    showUndoSnack(
      request.isAccepted
          ? '그만하기로 했어요. ${request.name}님에게도 알려요'
          : '거절했어요. ${request.name}님에게 알림은 가지 않아요',
      _help.undo,
    );
    widget.onLeft?.call();
  }

  Future<void> _pick() async {
    final WakeContact? contact;
    try {
      contact = await const ContactPicker().pick();
    } catch (_) {
      if (mounted) setState(() => _isTyping = true);
      return AppUtils.showSnackBar('연락처를 열지 못했어요. 번호를 직접 써 주세요');
    }
    if (contact != null) _save(contact);
  }

  void _save(WakeContact? contact) {
    if (contact != null && !_canCall(contact.number)) {
      return AppUtils.showSnackBar('전화를 걸 수 없는 번호예요');
    }
    _help.saveContact(
      _request.id,
      contact == null
          ? null
          : WakeContact(
              name: contact.name,
              number: PhoneCall.grouped(contact.number),
            ),
    );
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isTyping = false);
  }

  void _type() {
    _number.text = widget.contact?.number ?? '';
    setState(() => _isTyping = true);
  }

  static bool _canCall(String number) =>
      PhoneCall.dialable(number) != null && !PhoneCall.lacksAreaCode(number);

  @override
  Widget build(BuildContext context) {
    final request = _request;
    if (!request.isAccepted) {
      return AnswerCard(
        margin: widget.margin,
        face: FriendFace(name: request.name),
        title: '${request.name}님이 깨워 달라고 해요',
        lines: const ['알람에 10분 동안 답이 없을 때만 알려 드려요. 이른 새벽일 수 있어요'],
        no: '거절',
        onNo: _leave,
        yes: '깨워 줄게요',
        onYes: () => unawaited(_accept()),
      );
    }
    final contact = widget.contact;
    final isUrgent = request.isUrgentAt(widget.now.seoulInstant);
    return DutyCardFrame(
      margin: widget.margin,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _Head(request, now: widget.now, isUrgent: isUrgent),
          if (_isTyping)
            ..._field()
          else if (contact == null)
            ..._ways(isUrgent: isUrgent)
          else ...[
            if (isUrgent)
              AppNormalButton(
                text: '전화하기',
                semanticLabel: '${request.name}님에게 전화하기',
                onTap: () => PhoneCall.to(contact.number),
              ),
            PhoneRow(
              label: contact.name ?? '전화번호',
              phone: contact.number,
              onCall: isUrgent
                  ? null
                  : () => unawaited(PhoneCall.to(contact.number)),
            ),
          ],
          if (!_isTyping)
            Wrap(
              spacing: 16,
              children: [
                if (contact != null) AsideButton(label: '번호 바꾸기', onTap: _type),
                AsideButton(label: '그만하기', onTap: _leave),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _ways({required bool isUrgent}) => [
    Text(
      AppUtils.keepWords(
        isUrgent ? '전화번호를 고르면 바로 걸 수 있어요' : '전화번호를 넣어 두면 그때 바로 걸 수 있어요',
      ),
      style: TextStyle(
        color: context.colors.secondaryText,
        fontSize: 13.5,
        height: 1.5,
      ),
    ),
    TwoButtons(
      quiet: '직접 쓰기',
      onQuiet: _type,
      main: '연락처에서 고르기',
      onMain: () => unawaited(_pick()),
    ),
  ];

  List<Widget> _field() {
    final typed = _number.text.trim();
    final contact = widget.contact;
    final clears = typed.isEmpty && contact != null;
    return [
      LabeledField(
        label: '${_request.name}님 전화번호',
        child: DutyTextField(
          label: '${_request.name}님 전화번호',
          controller: _number,
          hint: '010-0000-0000',
          keyboardType: TextInputType.phone,
          maxLength: 30,
          onChanged: (_) => setState(() {}),
        ),
      ),
      TwoButtons(
        quiet: '연락처에서 고르기',
        onQuiet: () => unawaited(_pick()),
        main: clears ? '번호 지우기' : '저장',
        onMain: clears
            ? () => _save(null)
            : _canCall(typed)
            // Whose it is stays with a number that was not changed.
            ? () => _save(
                contact?.number == typed ? contact : WakeContact(number: typed),
              )
            : null,
      ),
    ];
  }
}

class _Head extends StatelessWidget {
  const _Head(this.request, {required this.now, required this.isUrgent});

  final WakeRequest request;
  final DateTime now;
  final bool isUrgent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final words = HelpWords.promise(request, now.seoulInstant);
    final name = '${request.name}님';
    final title = isUrgent ? '$name이 아직 답이 없어요' : name;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FriendFace(name: request.name),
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
                    fontSize: isUrgent ? 18 : 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
                Text(
                  AppUtils.keepWords(words),
                  semanticsLabel: words,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: isUrgent ? 14.5 : 13.5,
                    height: 1.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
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
