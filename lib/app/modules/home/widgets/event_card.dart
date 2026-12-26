import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/widgets/event_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class EventCard extends StatelessWidget {
  final Rx<Event> eventRx;
  final bool guestFallback;
  Event get event => eventRx.value;

  const EventCard({
    super.key,
    required this.eventRx,
    this.guestFallback = false,
  });

  @override
  Widget build(BuildContext context) {
    // Identify this card instance, even if another list contains the same event.
    final posterHeroTag = ('home', ObjectKey(eventRx));
    return Obx(
      () => EventTile(
        event: event,
        posterHeroTag: posterHeroTag,
        onTap: () => _onTap(context, posterHeroTag),
        onBookmarkTap: () async {
          HapticFeedback.mediumImpact();
          await _toggleBookmark();
        },
      ),
    );
  }

  void _onTap(BuildContext context, Object posterHeroTag) {
    EventDetailView.open(
      context,
      eventRx: eventRx,
      posterHeroTag: posterHeroTag,
      onBookmarkTap: _toggleBookmark,
    );
  }

  Future<void> _toggleBookmark() async {
    // The API flips the current value. Acting on a public result that says
    // false could remove an existing bookmark.
    if (guestFallback) {
      AppUtils.showSnackBar('북마크 상태를 확인하지 못했어요. 목록을 새로고침한 뒤 다시 시도해 주세요.');
      return;
    }
    await Get.find<HomeViewController>().onBookmarkButtonClick(eventRx);
  }
}
