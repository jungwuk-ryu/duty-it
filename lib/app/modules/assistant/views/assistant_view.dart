import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/chat_turn.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_chrome.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_composer.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_welcome.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_actions.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/widget_renderer.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:duty_it/app/widgets/size_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

/// The chat with the assistant: one conversation that goes on, the newest
/// question at the top of the screen while its answer flows in below it.
class AssistantView extends StatefulWidget {
  const AssistantView({super.key});

  @override
  State<AssistantView> createState() => _AssistantViewState();
}

class _AssistantViewState extends State<AssistantView> {
  final AssistantService _service = AssistantService.ensureRegistered();
  final _focus = FocusNode();
  final _toastKey = GlobalKey<ChatToastHostState>();
  final _centerKey = const ValueKey('recent');

  /// How far the conversation has gone under the header, from 0 to 1.
  final _underHeader = ValueNotifier<double>(0);

  /// Some of the conversation is below what shows.
  final _hasBelow = ValueNotifier<bool>(false);

  late final AssistantVisit? _visit;
  AssistantChatController? _chat;
  TurnHandlers? _handlers;
  StreamSubscription<ChatSignal>? _signals;
  Worker? _accountWorker;
  ScrollController _scroll = ScrollController();

  /// The conversation was taken to its end once it showed.
  final _settled = false.obs;
  bool _settling = false;

  /// The room the field and what is under it take at the bottom.
  final _bottomSpace = ValueNotifier<double>(0);

  // The conversation is built once for its chat, and keeps up with changes
  // on its own: the keyboard moving does not build it again.
  Widget? _body;
  Object? _bodyFor;

  /// Bumped when the user scrolls or a newer motion starts, so that an
  /// older one gives way.
  int _motion = 0;
  bool _nearEnd = true;

  /// Goes with the face, whatever the server calls it.
  static const _name = '콩이';

  /// Where a question just asked comes to rest: below the header and clear
  /// of the blur that fades out under it.
  static const _revealGap = 24.0;

  /// Room the way down takes above the field when it shows, which what a tap
  /// opened is kept clear of.
  static const _wayDownRoom = 44.0;
  double _composerHeight = ChatComposer.height;

  double _headerHeight = ChatHeader.extent;
  double? _bottomInset;

  /// Follows the answer as it grows, after the user went down to it.
  bool _stickToEnd = false;

  @override
  void initState() {
    super.initState();
    final argument = Get.arguments;
    _visit = argument is AssistantVisit ? argument : _service.visit.value;
    _bind(_service.chat);
    _accountWorker = ever<String?>(_service.account, (_) {
      if (!mounted) return;
      final chat = _service.chat;
      if (!identical(chat, _chat)) setState(() => _bind(chat));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_service.refreshStatus(visit: _visit));
    });
  }

  @override
  void dispose() {
    _accountWorker?.dispose();
    _leave();
    unawaited(_signals?.cancel());
    _scroll.dispose();
    _focus.dispose();
    _underHeader.dispose();
    _hasBelow.dispose();
    _bottomSpace.dispose();
    final service = _service;
    final visit = _visit;
    // After the tree settles: something may be watching.
    Future.microtask(() {
      if (!service.isClosed && service.visit.value == visit) {
        service.visit.value = null;
      }
    });
    super.dispose();
  }

  /// The chat this screen told it opened, until it tells it it left.
  AssistantChatController? _watching;

  void _leave() {
    final watching = _watching;
    _watching = null;
    if (watching != null && !watching.isClosed) watching.left();
  }

  void _bind(AssistantChatController? chat) {
    if (identical(chat, _chat) && _handlers != null) return;
    _leave();
    unawaited(_signals?.cancel());
    _signals = null;
    _chat = chat;
    _handlers = null;
    _settled.value = false;
    _settling = false;
    _body = null;
    _motion++;
    // A new conversation gets a list of its own.
    final old = _scroll;
    _scroll = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    if (chat == null) return;
    _handlers = TurnHandlers(
      chat: chat,
      ask: (text) => _send(text),
      toast: _showToast,
      openMemory: _openMemory,
      signIn: _signIn,
      openTab: MainViewController.showTab,
      buildWidget: (context, turn, slot, part) => AssistantWidgetView(
        turn: turn,
        slot: slot,
        part: part,
        handlers: _handlers!,
      ),
      openLink: (href) => unawaited(
        AssistantEntities.openLink(href, toast: _showToast, find: chat.entity),
      ),
      openDay: _openDay,
      bringInDuties: (question) => unawaited(_bringInDuties(question)),
      keepInView: (target) => unawaited(_keepInView(target)),
    );
    _signals = chat.signals.listen(_onSignal);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_chat, chat) || _watching != null) return;
      _watching = chat;
      unawaited(chat.opened());
    });
  }

  // ---------- Doing ----------

  void _onSignal(ChatSignal signal) {
    if (!mounted) return;
    switch (signal) {
      case AskedSignal():
        unawaited(_revealLatest());
      case ArrivedSignal(:final turn):
        // Asked on another phone: it comes up as if asked here, unless the
        // user is reading further up.
        if (_nearEnd && identical(_chat?.recent.lastOrNull, turn)) {
          _chat?.pin(turn);
          unawaited(_revealLatest());
        }
      case ToastSignal(:final message, :final done):
        _showToast(message, done: done);
    }
  }

  void _showToast(
    String message, {
    String? action,
    VoidCallback? onAction,
    bool done = false,
  }) {
    _toastKey.currentState?.show(
      message,
      action: action,
      onAction: onAction,
      done: done,
    );
  }

  int get _maxChars =>
      _service.status.value?.maxInputChars ??
      AssistantStatus.defaultMaxInputChars;

  /// Asks [text]. False when it could not be asked now.
  bool _send(String text) {
    final chat = _chat;
    if (chat == null) {
      _signIn();
      return false;
    }
    final question = text.trim();
    if (question.length > _maxChars) {
      _showToast('질문은 $_maxChars자까지 보낼 수 있어요.');
      return false;
    }
    return chat.send(question, screen: _visit?.screen, ref: _visit?.ref);
  }

  void _openDay(DateTime day) {
    MainViewController.showTab(MainViewController.calendar);
    if (!Get.isRegistered<CalendarViewController>()) return;
    Get.find<CalendarViewController>().showDay(day, animate: false);
  }

  Future<void> _bringInDuties(String question) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await bringInDuties(
      source: ImportSource.photo,
      goOn: (result) {
        if (!mounted) return;
        _showToast(
          result.words,
          action: '되돌리기',
          onAction: () => _showToast(result.takeBack(), done: true),
          done: true,
        );
        _send(question);
      },
    );
  }

  void _openMemory() {
    FocusManager.instance.primaryFocus?.unfocus();
    Get.toNamed(Routes.ASSISTANT_MEMORY);
  }

  void _signIn() {
    FocusManager.instance.primaryFocus?.unfocus();
    Get.toNamed(Routes.LOGIN);
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).maybePop();
  }

  // ---------- Scrolling ----------

  Future<void> _nextFrame() {
    final done = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) => done.complete());
    WidgetsBinding.instance.ensureVisualUpdate();
    return done.future;
  }

  /// Takes the conversation to its end, where it was left, before it shows.
  Future<void> _settleAtEnd() async {
    if (_settled.value || _settling) return;
    _settling = true;
    final motion = ++_motion;
    final scroll = _scroll;
    try {
      // The list learns its full length as it lays out what it reaches.
      for (var i = 0; i < 4; i++) {
        await _nextFrame();
        if (!mounted || motion != _motion || !scroll.hasClients) return;
        final position = scroll.position;
        final end = position.maxScrollExtent;
        if (i > 0 && (end - position.pixels).abs() < .5) break;
        position.jumpTo(end);
      }
    } finally {
      if (mounted && identical(scroll, _scroll)) {
        _settling = false;
        _settled.value = true;
      }
    }
  }

  /// Brings the question just asked to the top, its answer to come below.
  Future<void> _revealLatest() async {
    _stickToEnd = false;
    final motion = ++_motion;
    final scroll = _scroll;
    for (var i = 0; i < 3; i++) {
      await _nextFrame();
      if (!mounted || motion != _motion || !scroll.hasClients) return;
      final position = scroll.position;
      final end = position.maxScrollExtent;
      final distance = (end - position.pixels).abs();
      if (distance < 1) return;
      if (AssistantMotion.reduced(context) ||
          distance > position.viewportDimension * 3) {
        position.jumpTo(end);
        continue;
      }
      await position.animateTo(
        end,
        duration: Duration(
          milliseconds: (380 + distance * .3).clamp(420, 760).round(),
        ),
        curve: AssistantMotion.arrive,
      );
    }
  }

  Future<void> _scrollToEnd() async {
    final motion = ++_motion;
    final scroll = _scroll;
    // Asked for the end: it stays there while the answer still grows.
    _stickToEnd = true;
    for (var i = 0; i < 3; i++) {
      if (!mounted || motion != _motion || !scroll.hasClients) return;
      final position = scroll.position;
      final distance = position.maxScrollExtent - position.pixels;
      if (distance < 1) return;
      if (AssistantMotion.reduced(context)) {
        position.jumpTo(position.maxScrollExtent);
      } else {
        if (distance > position.viewportDimension * 3) {
          position.jumpTo(
            position.maxScrollExtent - position.viewportDimension,
          );
        }
        await position.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 560),
          curve: AssistantMotion.arrive,
        );
      }
      await _nextFrame();
    }
  }

  /// Brings what a tap opened in an answer into sight between the header and
  /// the field: all of it when it fits, else from its top.
  Future<void> _keepInView(BuildContext target) async {
    final motion = ++_motion;
    final scroll = _scroll;
    await _nextFrame();
    if (!mounted ||
        motion != _motion ||
        !scroll.hasClients ||
        !target.mounted) {
      return;
    }
    final position = scroll.position;
    final box = target.findRenderObject();
    // Measured in the conversation's own list, whatever scrolls inside it.
    final list = position.context.storageContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize || list is! RenderBox) return;
    final top = box.localToGlobal(Offset.zero, ancestor: list).dy;
    final bottom = top + box.size.height;
    final shownTop = MediaQuery.paddingOf(context).top + _headerHeight + 12;
    final shownBottom =
        position.viewportDimension - (_bottomInset ?? 0) - _wayDownRoom;
    final double by;
    if (top < shownTop) {
      by = top - shownTop;
    } else if (bottom > shownBottom) {
      // Down to its end, but never past its start.
      by = math.min(bottom - shownBottom, top - shownTop);
    } else {
      return;
    }
    final to = (position.pixels + by).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final distance = (to - position.pixels).abs();
    if (distance < 1) return;
    if (AssistantMotion.reduced(context)) {
      position.jumpTo(to);
      return;
    }
    await position.animateTo(
      to,
      duration: Duration(
        milliseconds: (300 + distance * .4).clamp(360, 640).round(),
      ),
      curve: AssistantMotion.arrive,
    );
  }

  bool _onScrollNotification(Notification notification) {
    final ScrollMetrics metrics;
    switch (notification) {
      case ScrollNotification(:final depth) when depth == 0:
        metrics = notification.metrics;
        final byUser = switch (notification) {
          ScrollStartNotification(:final dragDetails) => dragDetails != null,
          UserScrollNotification(:final direction) =>
            direction != ScrollDirection.idle,
          _ => false,
        };
        if (byUser) _motion++;
        // Going back up lets the answer grow without following it.
        if (notification case UserScrollNotification(
          direction: ScrollDirection.forward,
        )) {
          _stickToEnd = false;
        }
      case ScrollMetricsNotification(:final depth) when depth == 0:
        metrics = notification.metrics;
        final grown = metrics.maxScrollExtent - metrics.pixels;
        if (_stickToEnd &&
            grown > .5 &&
            (_chat?.busy ?? false) &&
            _scroll.hasClients) {
          _scroll.position.jumpTo(metrics.maxScrollExtent);
          return false;
        }
      default:
        return false;
    }
    if (metrics.axis != Axis.vertical) return false;
    _underHeader.value = ((metrics.pixels - metrics.minScrollExtent) / 24)
        .clamp(0.0, 1.0);
    final below = metrics.maxScrollExtent - metrics.pixels;
    _nearEnd = below < 48;
    // More than a row out of sight: the way down shows.
    _hasBelow.value = below > 64;
    final chat = _chat;
    if (chat != null &&
        _settled.value &&
        chat.olderState.value == HistoryState.idle &&
        metrics.pixels - metrics.minScrollExtent < metrics.viewportDimension) {
      unawaited(chat.loadOlder());
    }
    return false;
  }

  /// Keeps the end in sight as the keyboard or the field grows, when it was.
  void _followInsets(double bottomInset) {
    final before = _bottomInset;
    _bottomInset = bottomInset;
    // Only what is below this widget listens: it builds after this.
    _bottomSpace.value = bottomInset;
    if (before == null ||
        before == bottomInset ||
        !_nearEnd ||
        !_settled.value) {
      return;
    }
    final scroll = _scroll;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final position = scroll.position;
      if (position.pixels < position.maxScrollExtent) {
        position.jumpTo(position.maxScrollExtent);
      }
    });
  }

  // ---------- Building ----------

  /// From here on the header counts down.
  static const _fewLeft = 5;

  /// How many questions there are today, as long as nobody knows, and once
  /// few are left. In between it says what to ask.
  String? _statusLine() {
    final status = _service.status.value;
    if (status == null) return null;
    if (!status.available) {
      return status.switchedOff ? '지금은 쓸 수 없어요' : '잠시 쉬는 중이에요';
    }
    final quota = status.quota;
    if (quota == null) return null;
    if (quota.exhausted) return '오늘 질문을 모두 썼어요';
    if (quota.used <= 0) return '오늘 ${quota.limit}번 물어볼 수 있어요';
    if (quota.remaining <= _fewLeft) return '오늘 ${quota.remaining}번 남았어요';
    return _service.canAskAboutDuties
        ? '근무표와 행사, 공부를 물어봐요'
        : '채용과 행사, 공부를 물어봐요';
  }

  ChatOrigin? get _origin {
    final visit = _visit;
    if (visit == null) return null;
    final label = visit.label?.trim();
    final icon = switch (visit.screen) {
      'JOBS' || 'JOB_DETAIL' => Icons.work_outline_rounded,
      'EVENTS' || 'EVENT_DETAIL' => Icons.event_outlined,
      'VOLUNTEERS' || 'VOLUNTEER_DETAIL' => Icons.volunteer_activism_outlined,
      'COMPANIES' || 'COMPANY_DETAIL' => Icons.apartment_rounded,
      'BOOKMARKS' => Icons.bookmark_border_rounded,
      'CALENDAR' => Icons.calendar_today_rounded,
      _ => Icons.place_outlined,
    };
    if (label != null && label.isNotEmpty) {
      return ChatOrigin(icon: icon, text: '‘$label’ 보다가 열었어요');
    }
    final place = switch (visit.screen) {
      'JOBS' => '채용',
      'EVENTS' => '행사',
      'VOLUNTEERS' => '봉사',
      'COMPANIES' => '병원·기관',
      'BOOKMARKS' => '북마크',
      'CALENDAR' => '캘린더',
      'NOTIFICATIONS' => '알림함',
      _ => null,
    };
    if (place == null) return null;
    return ChatOrigin(icon: icon, text: '$place 화면에서 열었어요');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final topInset = media.padding.top + _headerHeight;
    final dockBottom = keyboard > 0
        ? keyboard + 8
        : math.max(media.padding.bottom, 12.0);
    // What scrolls by fades out behind the field as far up as it does without
    // a keyboard.
    final fadeExtent = dockBottom + _composerHeight + 44;
    final fadeEnd =
        math.min(
          fadeExtent,
          math.max(media.viewPadding.bottom, 12.0) + _composerHeight + 44,
        ) /
        fadeExtent;
    final bottomInset = dockBottom + _composerHeight + 28;
    _followInsets(bottomInset);
    final chat = _chat;

    return Scaffold(
      backgroundColor: colors.canvas,
      resizeToAvoidBottomInset: false,
      body: TurnToastScope(
        toast: _showToast,
        child: Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<Notification>(
                onNotification: _onScrollNotification,
                child: MediaQuery.removeViewInsets(
                  context: context,
                  removeBottom: true,
                  child: _bodyOf(chat, topInset),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: topInset + 24,
              child: IgnorePointer(
                child: ValueListenableBuilder<double>(
                  valueListenable: _underHeader,
                  builder: (context, value, child) => value <= 0
                      ? const SizedBox.shrink()
                      : Opacity(opacity: value, child: child),
                  child: const DuitScrollEdgeBlur(fadeExtent: 24),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SizeReporter(
                onHeight: (height) {
                  final extent = height - media.padding.top;
                  if ((extent - _headerHeight).abs() < .5) return;
                  setState(() => _headerHeight = extent);
                },
                child: chat == null
                    ? ChatHeader(title: _name, onClose: _close)
                    : Obx(
                        () => ChatHeader(
                          title: _name,
                          subtitle: _statusLine(),
                          onClose: _close,
                          onMore: _openMemory,
                        ),
                      ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: fadeExtent,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colors.canvas.withValues(alpha: 0),
                        colors.canvas.withValues(alpha: .9),
                        colors.canvas,
                      ],
                      stops: [0, .6 * fadeEnd, fadeEnd],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: dockBottom,
              child: SafeArea(
                top: false,
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FluidEntrance(
                          order: 2,
                          child: Center(child: ChatToastHost(key: _toastKey)),
                        ),
                        if (chat != null)
                          FluidEntrance.glass(
                            order: 2,
                            child: Center(
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _hasBelow,
                                builder: (context, below, _) => Obx(
                                  () => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: ScrollDownButton(
                                      visible: below && !chat.isEmpty,
                                      writing: chat.busy,
                                      onPressed: () =>
                                          unawaited(_scrollToEnd()),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        FluidEntrance(
                          order: 2,
                          child: SizeReporter(
                            onHeight: (height) {
                              if ((height - _composerHeight).abs() < .5) return;
                              setState(() => _composerHeight = height);
                            },
                            child: chat == null
                                ? _SignInButton(onPressed: _signIn)
                                : _composer(chat),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _composer(AssistantChatController chat) {
    return Obx(() {
      final active = chat.active.value;
      final empty = chat.isEmpty;
      final maxChars = _maxChars;
      // With the day's questions used, the field says when they come back.
      // It still sends: the server knows best when the day turns.
      final quota = _service.status.value?.quota;
      final resetsAt = quota?.resetsAt;
      final waiting =
          quota != null &&
          quota.exhausted &&
          (resetsAt == null || resetsAt.isAfter(DateTime.now()));
      final hints = _service.canAskAboutDuties
          ? ChatComposer.dutyHints
          : ChatComposer.exampleHints;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: active ?? _never,
            builder: (context, _) => ChatComposer(
              controller: chat.composer,
              focusNode: _focus,
              onSend: _send,
              onStop: chat.stop,
              working: active?.running ?? false,
              stopping: active?.stopRequested ?? false,
              placeholder: waiting
                  ? '${DailyLimitCard.refillAt(resetsAt)} 다시 물어볼 수 있어요'
                  : ChatComposer.defaultPlaceholder,
              hints: empty && !waiting ? hints : const [],
              maxChars: maxChars,
            ),
          ),
          const _MayBeWrong(),
        ],
      );
    });
  }

  static final _never = ChangeNotifier();

  Widget _bodyOf(AssistantChatController? chat, double topInset) {
    final key = (chat, topInset);
    final cached = _body;
    if (cached != null && _bodyFor == key) return cached;
    _bodyFor = key;
    return _body = chat == null
        ? _welcomeWith(
            (bottom) => ChatWelcome(
              suggestions: const [],
              onAsk: (_) => _signIn(),
              origin: _origin,
              padding: EdgeInsets.only(top: topInset + 20, bottom: bottom),
            ),
          )
        : _chatBody(chat, topInset);
  }

  /// A welcome laid out above the field, wherever the field is.
  Widget _welcomeWith(Widget Function(double bottom) builder) =>
      ValueListenableBuilder<double>(
        valueListenable: _bottomSpace,
        builder: (context, bottom, _) => builder(bottom),
      );

  Widget _chatBody(AssistantChatController chat, double topInset) {
    final conversation = _conversation(chat, topInset);
    final loadingView = _HistoryLoading(topInset: topInset);
    return Obx(() {
      final empty = chat.isEmpty;
      final history = chat.historyState.value;
      // Not read yet counts as on its way, so the welcome does not flash.
      final loading =
          empty &&
          (history == HistoryState.loading || history == HistoryState.idle);
      final welcome = empty && !loading;
      final settled = _settled.value;
      if (!empty && !settled) unawaited(_settleAtEnd());
      return Stack(
        fit: StackFit.expand,
        children: [
          _Presence(
            visible: !empty && settled,
            keep: true,
            duration: const Duration(milliseconds: 260),
            child: conversation,
          ),
          _Presence(visible: welcome, child: _welcome(chat, topInset, history)),
          _Presence(visible: loading, child: loadingView),
        ],
      );
    });
  }

  Widget _welcome(
    AssistantChatController chat,
    double topInset,
    HistoryState history,
  ) {
    return _welcomeWith(
      (bottom) => Obx(
        () => ChatWelcome(
          suggestions: _service.status.value?.suggestions ?? const [],
          countsDuties: _service.canAskAboutDuties,
          onAsk: _send,
          origin: _origin,
          notice: history == HistoryState.failed
              ? _HistoryNotice(
                  onRetry: () => unawaited(chat.ensureLoaded(refresh: true)),
                )
              : null,
          padding: EdgeInsets.only(top: topInset + 20, bottom: bottom),
        ),
      ),
    );
  }

  Widget _conversation(AssistantChatController chat, double topInset) {
    final handlers = _handlers!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        // Where the newest turns start, and a question asked comes to rest.
        final anchor = height <= 0
            ? 0.0
            : ((topInset + _revealGap) / height).clamp(0.0, 1.0);
        return Obx(() {
          final older = chat.older.toList(growable: false);
          final recent = chat.recent.toList(growable: false);
          final pinned = chat.pinned.value;
          Widget item(ChatTurn turn, ChatTurn? previous, {required bool last}) {
            return _TurnItem(
              key: ObjectKey(turn),
              turn: turn,
              previous: previous,
              handlers: handlers,
              last: last,
              room: identical(turn, pinned)
                  ? (bottom) =>
                        math.max(0.0, height - topInset - _revealGap - bottom)
                  : null,
              bottomSpace: _bottomSpace,
            );
          }

          int? indexOf(List<ChatTurn> turns, Key key) {
            if (key is! ObjectKey) return null;
            final index = turns.indexWhere(
              (turn) => identical(turn, key.value),
            );
            return index < 0 ? null : index;
          }

          return CustomScrollView(
            controller: _scroll,
            center: _centerKey,
            anchor: anchor,
            scrollCacheExtent: const ScrollCacheExtent.pixels(900),
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: topInset)),
              SliverToBoxAdapter(
                child: Obx(() {
                  final state = chat.olderState.value;
                  // A single question's time already marks where the
                  // conversation starts.
                  final alone = older.length + recent.length < 2;
                  return _OlderStatus(
                    state: state == HistoryState.end && alone
                        ? HistoryState.idle
                        : state,
                    onRetry: () => unawaited(chat.loadOlder()),
                  );
                }),
              ),
              // Grows upward from where the two lists meet: the newest of
              // the older turns first.
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => item(
                      older[index],
                      index + 1 < older.length ? older[index + 1] : null,
                      last: false,
                    ),
                    childCount: older.length,
                    findChildIndexCallback: (key) => indexOf(older, key),
                  ),
                ),
              ),
              SliverPadding(
                key: _centerKey,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => item(
                      recent[index],
                      index > 0
                          ? recent[index - 1]
                          : (older.isEmpty ? null : older.first),
                      last: index == recent.length - 1,
                    ),
                    childCount: recent.length,
                    findChildIndexCallback: (key) => indexOf(recent, key),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: ValueListenableBuilder<double>(
                  valueListenable: _bottomSpace,
                  builder: (context, bottom, _) => SizedBox(height: bottom),
                ),
              ),
            ],
          );
        });
      },
    );
  }
}

/// A question and its answer in the list, with the time above it when it
/// was asked apart from the one before.
class _TurnItem extends StatelessWidget {
  const _TurnItem({
    super.key,
    required this.turn,
    required this.previous,
    required this.handlers,
    required this.last,
    required this.bottomSpace,
    this.room,
  });

  final ChatTurn turn;
  final ChatTurn? previous;
  final TurnHandlers handlers;
  final bool last;
  final ValueListenable<double> bottomSpace;

  /// For the latest question: the room kept below it for its answer to grow
  /// into, given the room the field takes at the bottom.
  final double Function(double bottom)? room;

  @override
  Widget build(BuildContext context) {
    final time = turn.createdAt.toLocal();
    final showTime = TimeDivider.between(previous?.createdAt.toLocal(), time);
    final content = Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showTime) TimeDivider(time: time),
          TurnView(turn: turn, handlers: handlers),
        ],
      ),
    );
    final room = this.room;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: room == null
            ? content
            : ValueListenableBuilder<double>(
                valueListenable: bottomSpace,
                builder: (context, bottom, child) => ConstrainedBox(
                  constraints: BoxConstraints(minHeight: room(bottom)),
                  child: child,
                ),
                child: content,
              ),
      ),
    );
  }
}

/// What to keep in mind about every answer.
class _MayBeWrong extends StatelessWidget {
  const _MayBeWrong();

  static const _text = 'AI 답은 틀릴 수 있어요 · 처방과 병원 지침이 먼저예요';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 7, 12, 0),
    child: Text(
      AppUtils.keepWords(_text),
      semanticsLabel: _text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11,
        height: 1.4,
        color: AssistantColors.of(context).muted,
      ),
    ),
  );
}

/// Earlier turns being read, or a way to read them again.
class _OlderStatus extends StatelessWidget {
  const _OlderStatus({required this.state, required this.onRetry});

  final HistoryState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final child = switch (state) {
      HistoryState.loading => const Padding(
        key: ValueKey('loading'),
        padding: EdgeInsets.only(bottom: 20),
        child: Center(
          child: AssistantFace(size: 32, motion: FaceMotion.thinking),
        ),
      ),
      HistoryState.failed => Padding(
        key: const ValueKey('failed'),
        padding: const EdgeInsets.only(bottom: 20),
        child: Center(
          child: PillButton(label: '이전 대화 다시 불러오기', onPressed: onRetry),
        ),
      ),
      HistoryState.end => Padding(
        key: const ValueKey('end'),
        padding: const EdgeInsets.only(bottom: 24),
        child: Text(
          '여기서부터 대화가 이어져요',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: colors.muted),
        ),
      ),
      _ => const SizedBox(key: ValueKey('idle'), width: double.infinity),
    };
    return AppAnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: AssistantMotion.arrive,
      alignment: Alignment.bottomCenter,
      child: child,
    );
  }
}

/// The history is on its way, before anything shows.
class _HistoryLoading extends StatefulWidget {
  const _HistoryLoading({required this.topInset});

  final double topInset;

  @override
  State<_HistoryLoading> createState() => _HistoryLoadingState();
}

class _HistoryLoadingState extends State<_HistoryLoading> {
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    // A quick answer shows no wait at all.
    _timer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 300),
      child: Padding(
        padding: EdgeInsets.only(top: widget.topInset),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AssistantFace(size: 52, motion: FaceMotion.thinking),
              const SizedBox(height: 14),
              Text(
                '대화를 불러오고 있어요',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Earlier questions did not load, and a way to try again; asking still
/// works.
class _HistoryNotice extends StatelessWidget {
  const _HistoryNotice({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final message = Text(
      '지난 대화를 불러오지 못했어요',
      style: TextStyle(fontSize: 13, color: colors.secondary),
    );
    final button = PillButton(
      label: '다시 불러오기',
      onPressed: onRetry,
      dense: true,
    );
    // Large text leaves no room for the message beside its button.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: colors.subtleFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: colors.secondary),
          const SizedBox(width: 8),
          Flexible(
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [message, const SizedBox(height: 8), button],
                  )
                : message,
          ),
          if (!stacked) ...[const SizedBox(width: 6), button],
        ],
      ),
    );
  }
}

/// In place of the field for a guest: signing in comes first.
class _SignInButton extends StatelessWidget {
  const _SignInButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Semantics(
      button: true,
      label: '로그인하고 물어보기',
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: ChatComposer.height),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: BorderRadius.circular(27),
              boxShadow: [
                BoxShadow(
                  color: colors.accent.withValues(alpha: .3),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Center(
              heightFactor: 1,
              child: Text(
                '로그인하고 물어보기',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades its child in and out, taking it away once gone unless [keep].
class _Presence extends StatefulWidget {
  const _Presence({
    required this.visible,
    required this.child,
    this.keep = false,
    this.duration = const Duration(milliseconds: 420),
  });

  final bool visible;
  final Widget child;
  final bool keep;
  final Duration duration;

  @override
  State<_Presence> createState() => _PresenceState();
}

class _PresenceState extends State<_Presence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible ? 1 : 0,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );

  @override
  void didUpdateWidget(_Presence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (AssistantMotion.reduced(context)) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final gone = _controller.value == 0 && !widget.visible;
        if (gone && !widget.keep) return const SizedBox.shrink();
        return IgnorePointer(
          ignoring: !widget.visible,
          child: ExcludeSemantics(
            excluding: !widget.visible,
            child: Opacity(opacity: _opacity.value, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}
