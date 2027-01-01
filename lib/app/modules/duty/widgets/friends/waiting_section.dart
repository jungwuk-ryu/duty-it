import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/gathering.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/first_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Under the calendar of somebody who has a job and waits for it to begin:
/// who starts with them and when, and the place for their first roster.
class WaitingSection extends StatelessWidget {
  const WaitingSection({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<DutyStore>() ||
        !Get.isRegistered<DutySpaceController>()) {
      return const SizedBox.shrink();
    }
    final store = Get.find<DutyStore>();
    final service = FriendService.current;
    return Obx(
      () => store.settings.value.role != DutyRole.waiting
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (service != null) _Colleagues(service),
                _Ahead(service),
              ],
            ),
    );
  }
}

class _Colleagues extends StatefulWidget {
  const _Colleagues(this.service);

  final FriendService service;

  @override
  State<_Colleagues> createState() => _ColleaguesState();
}

class _ColleaguesState extends State<_Colleagues> {
  FriendService get _service => widget.service;

  @override
  void initState() {
    super.initState();
    if (_service.isOffered.value) unawaited(_service.refreshIfOld());
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      if (!_service.isOffered.value) return const SizedBox.shrink();
      final isSignedIn = _service.isSignedIn.value;
      final book = _service.book.value;
      // Nobody is asked to gather before it is known whether they have.
      if (isSignedIn && book.at == null) return const SizedBox.shrink();
      final gatherings = Gathering.among(book.groups);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WaitingForMe.from(book, now: now),
          if (gatherings.isEmpty)
            const _Together()
          else
            for (final group in gatherings)
              _Gathering(
                group,
                key: ValueKey(group.id),
                friends: book.friends,
                today: AppUtils.calendarDay(now),
              ),
        ],
      );
    }),
  );
}

/// What it is good for to come together before there is any roster.
class _Together extends StatelessWidget {
  const _Together();

  @override
  Widget build(BuildContext context) => DutyCard(
    title: '입사 동기와 먼저 모여 볼까요?',
    note:
        '한 명이 동기를 모으고, 나머지는 QR을 찍거나 코드를 입력해요. '
        '누가 언제 시작하는지 서로 보여요.',
    child: TwoButtons(
      quiet: '코드 입력',
      onQuiet: () =>
          unawaited(AddFriendSheet.show(context, way: AddFriendWay.code)),
      main: '동기 모으기',
      onMain: () =>
          unawaited(FriendRoomSheet.show(context, name: newColleagues)),
    ),
  );
}

class _Gathering extends StatelessWidget {
  const _Gathering(
    this.group, {
    super.key,
    required this.friends,
    required this.today,
  });

  final FriendGroup group;
  final List<Friend> friends;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasMine = group.startOn != null;
    return DutyCardFrame(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    group.name,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.3,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
              AsideButton(
                label: '더 부르기',
                onTap: () =>
                    unawaited(FriendRoomSheet.show(context, group: group)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FirstDays(group, friends: friends, today: today),
          const SizedBox(height: 14),
          WideButton(
            label: hasMine ? '내 시작일 바꾸기' : '내 시작일 넣기',
            isMain: !hasMine,
            onTap: () => unawaited(pickFirstDay(context, group)),
          ),
        ],
      ),
    );
  }
}

/// Everybody I have, and the way on once there is a roster.
class _Ahead extends StatelessWidget {
  const _Ahead(this.service);

  final FriendService? service;

  @override
  Widget build(BuildContext context) => DutyCardFrame(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (service case final service?)
          Obx(() {
            final count = service.book.value.friends.length;
            return count == 0 || !service.isOffered.value
                ? const SizedBox.shrink()
                : RecordLink(
                    icon: Icons.group_outlined,
                    title: '친구 $count명',
                    note: '서로 보이는 것을 바꾸거나 친구를 끊을 수 있어요',
                    onTap: () => unawaited(FriendListView.open()),
                  );
          }),
        RecordLink(
          icon: Icons.calendar_month_outlined,
          title: '첫 근무표를 받았어요',
          note: '넣으면 이 캘린더가 근무표로 바뀌어요. 북마크는 북마크 탭에 그대로 있어요',
          onTap: startRoster,
        ),
      ],
    ),
  );
}
