import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/blocked_people_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/invitation_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_helper_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Opens the pages of the app that alarms lead to, and what friends sent as a
/// link, once the main screen is there.
class AppLinkService extends GetxService {
  AppLinkService({Future<void> Function(AppLink link)? open})
    : _open = open ?? _openInApp;

  final Future<void> Function(AppLink link) _open;
  bool _navigationReady = false;
  AppLink? _pending;

  // Auth resets force-delete Get services without restarting the link stream.
  static AppLinkService ensureRegistered() => Get.isRegistered<AppLinkService>()
      ? Get.find<AppLinkService>()
      : Get.put(AppLinkService(), permanent: true);

  void markNavigationReady() {
    _navigationReady = true;
    final pending = _pending;
    _pending = null;
    if (pending != null) open(pending);
  }

  /// The invitation that waits for somebody who is new to the app. They choose
  /// what to see first, and are told meanwhile who sent for them.
  final invitation = Rxn<AppLink>();
  bool _keepsInvitations = false;

  void keepInvitations() => _keepsInvitations = true;

  /// The person is in: whoever sent for them is next.
  void openInvitation() {
    _keepsInvitations = false;
    final link = invitation.value;
    if (link == null) return;
    invitation.value = null;
    open(link);
  }

  void open(AppLink link) {
    if (_keepsInvitations && link.isInvitation) {
      invitation.value = link;
    } else if (_navigationReady) {
      unawaited(_open(link));
    } else {
      _pending = link;
    }
  }

  static Future<void> _openInApp(AppLink link) => switch (link) {
    InviteLink(:final token) => ReceivedLinkSheet.show(Get.context!, token),
    RoomLink(:final token) => FriendRoomSheet.show(Get.context!, token: token),
    WardInviteLink(:final token) => WardJoinSheet.show(
      Get.context!,
      token: token,
    ),
    CandidacyLink(:final posting) => _openCandidacy(posting),
    WakeAlarmsLink() => _openAlarms(),
    WakeRequestsLink() || WakeHelperLink() => _openHelp(link),
    _ => _openFriends(link),
  };

  static Future<void> _openCandidacy(int posting) async {
    final book = CandidacyBook.current;
    if (book == null) return;
    bool isListed() => book.candidacies.value.containsKey(posting);
    if (!isListed()) {
      // Put on the list on another phone, it may not have come here yet.
      final place = _place;
      await DutySyncService.current?.sync();
      if (_place != place) return;
    }
    if (isListed()) {
      CandidacyActions.open(posting);
    } else {
      // Taken off since. The posting is still there to read.
      await PushNavigationService.ensureRegistered().open({
        'jobPostingId': posting,
      });
    }
  }

  static Future<void> _openAlarms() async {
    final keeper = WakeKeeper.current;
    if (keeper == null) return;
    // Right after the start the phone has not told yet how it is doing. It may
    // be about to, and is not asked for less in the meantime.
    if (keeper.standing == null) await keeper.handIn();
    final standing = keeper.standing;
    if (standing == null) return;
    MainViewController.showTab(MainViewController.calendar);
    // The phone is the one that rings.
    await (standing == WakeStanding.timesOnly
        ? WakeSheet.show(Get.context!)
        : WakeCheckSheet.show(Get.context!));
  }

  /// Over whatever is on the screen: somebody may need a call right now.
  static Future<void> _openHelp(AppLink link) async {
    final help = WakeHelp.current;
    if (help == null) return;
    final arriving = help.refreshIfOld();
    if (!help.isOffered.value) await arriving;
    if (!help.isOffered.value) return;
    await (link is WakeRequestsLink
        ? WakeRequestsSheet.show(Get.context!)
        : WakeHelperSheet.show(Get.context!));
  }

  static Future<void> _openFriends(AppLink link) async {
    final service = FriendService.current;
    if (service == null) return;
    // What an alarm tells is newer than what is here. Where nothing is yet,
    // there is no tab before the answer either.
    final arriving = service.refresh();
    if (!service.isOffered.value) await arriving;
    if (!service.isOffered.value) return;

    final role = Get.find<DutyStore>().settings.value.role;
    final isNurse = role == DutyRole.nurse;
    if (isNurse) {
      final look = Get.find<DutySpaceController>().friends;
      switch (link) {
        case WardLink(:final me, :final month):
          if (me != null) service.wards.pick(me);
          look.openWard(month: month);
        case _:
          look.open(FriendScope.everyone);
      }
      MainViewController.showTab(MainViewController.dutyFriends);
    }
    final place = _place;

    /// Whether [isThere], now or once the answer came. It is not where the
    /// person went on in the meantime.
    Future<bool> has(bool Function() isThere) async {
      if (isThere()) return true;
      await arriving;
      return isThere() && _place == place;
    }

    switch (link) {
      case FriendPageLink(:final id):
        if (await has(() => service.book.value.friend(id) != null)) {
          await FriendSheet.show(Get.context!, id);
        }
      case MeetupLink(:final day, :final isMine):
        bool hosts() =>
            service.book.value.meetups.hosting.any((it) => it.day == day);
        bool isInvited() =>
            service.book.value.meetups.invited.any((it) => it.day == day);
        if (!await has(isMine ? hosts : () => isInvited() || hosts())) return;
        await (isMine || !isInvited()
            ? MeetupSheet.show(Get.context!, day)
            : InvitationSheet.show(Get.context!, day));
      case BlockedPeopleLink():
        await BlockedPeopleSheet.show(Get.context!);
      case FriendsLink() when role == DutyRole.waiting:
        await FriendListView.open();
      case _ when !isNurse:
        // Friends have their page beside the roster.
        await DutyRoleSheet.show(Get.context!);
      case _:
        break;
    }
  }

  /// What is on the screen: the page or sheet on top, and the tab.
  static (Route<dynamic>?, int?) get _place {
    Route<dynamic>? top;
    Get.key.currentState?.popUntil((route) {
      top = route;
      return true; // Only looks.
    });
    return (
      top,
      Get.isRegistered<MainViewController>()
          ? Get.find<MainViewController>().pageIndex.value
          : null,
    );
  }
}
