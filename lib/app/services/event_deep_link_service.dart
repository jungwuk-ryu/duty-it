import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:get/get.dart';

/// Wait for splash initialization before opening a cold-start event link.
class EventDeepLinkService extends GetxService {
  EventDeepLinkService({
    Future<RequestResult<EventDetail>> Function(int)? fetchDetail,
    this.showDetail,
    void Function(String)? showError,
  }) : _fetchDetail = fetchDetail ?? _fetchEventDetail,
       _showError = showError ?? AppUtils.showSnackBar;

  final Future<RequestResult<EventDetail>> Function(int) _fetchDetail;
  final void Function(EventDetail)? showDetail;
  final void Function(String) _showError;
  bool _navigationReady = false;
  int? _pendingEventId;
  int? _loadingEventId;
  int _request = 0;

  // Auth resets force-delete Get services without restarting the app-link stream.
  static EventDeepLinkService ensureRegistered() =>
      Get.isRegistered<EventDeepLinkService>()
      ? Get.find<EventDeepLinkService>()
      : Get.put(EventDeepLinkService(), permanent: true);

  void markNavigationReady() {
    _navigationReady = true;
    final eventId = _pendingEventId;
    _pendingEventId = null;
    if (eventId != null) unawaited(openEvent(eventId));
  }

  Future<void> openEvent(int eventId) async {
    if (eventId <= 0 || isClosed) return;
    if (!_navigationReady) {
      _pendingEventId = eventId;
      return;
    }
    if (Get.currentRoute == '/events/$eventId') {
      _request++;
      _loadingEventId = null;
      return;
    }
    if (_loadingEventId == eventId) return;
    final request = ++_request;
    _loadingEventId = eventId;
    try {
      final result = await _fetchDetail(eventId);
      // A newer link takes precedence over an earlier, slower API request.
      if (request != _request) return;
      if (result is RequestSuccess<EventDetail> &&
          result.data.event.id == eventId &&
          result.data.status != 'PENDING') {
        final show = showDetail;
        if (show != null) {
          show(result.data);
        } else {
          _showEventDetail(result.data, guestFallback: result.guestFallback);
        }
      } else {
        _showError('행사 정보를 찾을 수 없어요. 다시 시도해 주세요.');
      }
    } catch (_) {
      if (request == _request) {
        _showError('행사 정보를 불러오지 못했어요. 다시 시도해 주세요.');
      }
    } finally {
      if (request == _request) _loadingEventId = null;
    }
  }

  @override
  void onClose() {
    _request++;
    _navigationReady = false;
    super.onClose();
  }

  static Future<RequestResult<EventDetail>> _fetchEventDetail(int id) =>
      Get.find<ApiClient>().getEventDetail(id);

  static void _showEventDetail(
    EventDetail detail, {
    required bool guestFallback,
  }) {
    final eventRx = detail.event.obs..needsBookmarkRefresh = guestFallback;
    Get.to(
      () => EventDetailView(
        eventRx: eventRx,
        initialDetail: detail,
        onBookmarkTap: () =>
            Get.find<HomeViewController>().onBookmarkButtonClick(eventRx),
      ),
      routeName: '/events/${detail.event.id}',
    );
  }
}
