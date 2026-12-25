import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/modules/home/widgets/event_subscription_intro_dialog.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Introduce subscriptions after an authenticated, ready list settles. This
/// also reaches existing signed-in accounts after updating, without a re-login.
class EventSubscriptionPrompt extends StatefulWidget {
  const EventSubscriptionPrompt({
    super.key,
    required this.canOffer,
    required this.child,
    this.service,
    this.onChoose,
  });

  final bool Function() canOffer;
  final Widget child;
  final EventSubscriptionPromptService? service;
  final Future<void> Function()? onChoose;

  @override
  State<EventSubscriptionPrompt> createState() =>
      _EventSubscriptionPromptState();
}

class _EventSubscriptionPromptState extends State<EventSubscriptionPrompt>
    with WidgetsBindingObserver {
  EventSubscriptionPromptService? _service;
  StreamSubscription<String?>? _authSubscription;
  Timer? _idle;
  Route<dynamic>? _dialogRoute;
  String? _dialogUid;
  bool _scrolling = false;
  bool _pointerDown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service =
        widget.service ??
        (Get.isRegistered<EventSubscriptionPromptService>()
            ? Get.find<EventSubscriptionPromptService>()
            : null);
    _authSubscription = _service?.authChanges.listen((_) {
      _idle?.cancel();
      _scrolling = false;
      if (_dialogUid != _service?.currentUid()) _removeDialog();
      _scheduleOffer();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleOffer());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleOffer();
  }

  @override
  void didUpdateWidget(covariant EventSubscriptionPrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleOffer();
  }

  void _scheduleOffer() {
    _idle?.cancel();
    _idle = null;
    if (_service?.currentUid() == null || !_canPresent()) return;
    _idle = Timer(const Duration(seconds: 3), () {
      _idle = null;
      _offer();
    });
  }

  bool _canPresent() {
    if (!mounted ||
        _scrolling ||
        _pointerDown ||
        _service?.isSessionReady() != true ||
        !widget.canOffer()) {
      return false;
    }
    final media = MediaQuery.of(context);
    final rootMedia = MediaQuery.of(
      Navigator.of(context, rootNavigator: true).context,
    );
    final editing =
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>() !=
        null;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        ModalRoute.of(context)?.isCurrent == true &&
        !media.accessibleNavigation &&
        media.viewInsets.bottom == 0 &&
        rootMedia.viewInsets.bottom == 0 &&
        !editing &&
        DuitSidebar.maybeOf(context)?.isOpen != true;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification) {
      _idle?.cancel();
      _scrolling = true;
    }
    if (notification is ScrollEndNotification) {
      _scrolling = false;
      _scheduleOffer();
    }
    return false;
  }

  Future<void> _offer() async {
    final service = _service;
    if (service == null || !_canPresent()) return;
    final uid = service.currentUid();
    if (!await service.claim(canPresent: _canPresent) ||
        !mounted ||
        !_canPresent()) {
      return;
    }
    final layout = DuoLayoutData.of(context);
    final origin =
        (context.findRenderObject() as RenderBox?)?.localToGlobal(
          Offset.zero,
        ) ??
        Offset.zero;
    _dialogUid = uid;
    unawaited(HomeWidgetService.current?.noteIntroduction());
    final choose = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      barrierLabel: '새 행사 알림 안내 닫기',
      anchorPoint: Offset(
        math.max(origin.dx, layout.contentBounds.left) + 24,
        origin.dy + 24,
      ),
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
      builder: (dialogContext) {
        _dialogRoute = ModalRoute.of(dialogContext);
        if (!mounted || service.currentUid() != uid) {
          _removeDialog();
          return const SizedBox.shrink();
        }
        return const EventSubscriptionIntroDialog();
      },
    );
    _dialogRoute = null;
    _dialogUid = null;
    if (choose != true ||
        !mounted ||
        service.currentUid() != uid ||
        !_canPresent()) {
      return;
    }
    if (widget.onChoose case final onChoose?) {
      await onChoose();
    } else {
      await Get.toNamed(
        Routes.NOTIFICATION_FILTER,
        arguments: NotificationFilterMode.event,
      );
    }
  }

  void _removeDialog() {
    final route = _dialogRoute;
    _dialogRoute = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleOffer();
    } else {
      _idle?.cancel();
    }
  }

  @override
  void dispose() {
    _idle?.cancel();
    _authSubscription?.cancel();
    _removeDialog();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Listener(
          onPointerDown: (_) {
            _pointerDown = true;
            _idle?.cancel();
          },
          onPointerUp: (_) {
            _pointerDown = false;
            _scheduleOffer();
          },
          onPointerCancel: (_) {
            _pointerDown = false;
            _scheduleOffer();
          },
          child: widget.child,
        ),
      );
}
