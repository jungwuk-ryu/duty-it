import 'dart:async';

import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/help_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Whom I promised to call when they do not get up, on the way to the sheet
/// about it. Whoever needs a call now has a card of their own on the page.
class WakePromises extends StatelessWidget {
  const WakePromises({super.key, required this.now});

  /// By the clock in Korea.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final help = WakeHelp.current;
    if (help == null) return const SizedBox.shrink();
    return Obx(() {
      final promised = [
        for (final request in help.requests.value)
          if (request.isAccepted && !request.isUrgentAt(now.seoulInstant))
            request,
      ];
      if (promised.isEmpty) return const SizedBox.shrink();
      final contacts = help.contacts.value;
      final unreached = [
        for (final request in promised)
          if (!contacts.containsKey(request.id)) request,
      ];
      return DutyCardFrame(
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        child: RecordLink(
          icon: Icons.call_outlined,
          title: '깨워 주기',
          note: _wordsOf(promised, unreached),
          needsCare: unreached.isNotEmpty,
          onTap: () => unawaited(WakeRequestsSheet.show(context)),
        ),
      );
    });
  }

  String _wordsOf(List<WakeRequest> promised, List<WakeRequest> unreached) {
    String names(List<WakeRequest> requests) =>
        FriendWords.names(requests.map((request) => request.name));
    if (unreached.isNotEmpty) {
      return '${names(unreached)} 전화번호를 아직 안 넣었어요';
    }
    if (promised case [final only] when only.alertedAt != null) {
      return '${only.name}님 · ${HelpWords.promise(only, now.seoulInstant)}';
    }
    return '${names(promised)}이 답이 없으면 알려 드려요';
  }
}
