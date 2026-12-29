import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/start/first_look.dart';
import 'package:duty_it/app/modules/start/widgets/rise.dart';
import 'package:duty_it/app/modules/start/widgets/roster_door.dart';
import 'package:duty_it/app/modules/start/widgets/sky_passage.dart';
import 'package:duty_it/app/modules/start/widgets/small_door.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The very first page: what somebody would like to see first. One tap is the
/// answer and the way in, and nothing else is asked here.
///
/// It lies over the main page, which gets ready meanwhile.
class WelcomeView extends StatefulWidget {
  const WelcomeView({super.key});

  static const routeName = '/welcome';

  static void open() {
    AppLinkService.ensureRegistered().keepInvitations();
    unawaited(
      Get.key.currentState!.push(
        PageRouteBuilder<void>(
          settings: const RouteSettings(name: routeName),
          // It goes on from the splash by itself.
          transitionDuration: Duration.zero,
          reverseTransitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (_, _, _) => const WelcomeView(),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
    );
  }

  @override
  State<WelcomeView> createState() => _WelcomeViewState();
}

class _WelcomeViewState extends State<WelcomeView>
    with SingleTickerProviderStateMixin, SignInRefresh {
  final _store = Get.find<DutyStore>();
  final _space = Get.find<DutySpaceController>();
  final _links = AppLinkService.ensureRegistered();

  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  final _logo = GlobalKey();
  Rect? _logoPlace;
  final _roster = GlobalKey();
  late final List<StreamSubscription<Object?>> _listening;

  List<Glimpse> _events = const [];
  List<Glimpse> _jobs = const [];

  /// Who sent the link that brought somebody here, once that is known.
  String? _inviter;

  /// The account is being asked whether it has the answer already.
  bool _isAskingAccount = false;
  bool _isLeaving = false;

  @override
  void initState() {
    super.initState();
    _listening = [
      // The answer came from another device of the account.
      if (FirstStart.current case final first?)
        first.isAsking.listen((asks) {
          if (!asks) _goAlong();
        }),
      _links.invitation.listen((_) => unawaited(_seeInviter())),
    ];
    unawaited(_seeInviter());
    unawaited(_lookIntoLists());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _entrance.value = 1;
      } else {
        setState(() => _logoPlace = _placeOf(_logo));
        unawaited(_entrance.forward());
      }
    });
  }

  @override
  void dispose() {
    for (final subscription in _listening) {
      unawaited(subscription.cancel());
    }
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _lookIntoLists() => Future.wait([
    FirstLook.events(now: _space.readNow().seoulInstant).then((events) {
      if (mounted) setState(() => _events = events);
    }),
    FirstLook.jobs().then((jobs) {
      if (mounted) setState(() => _jobs = jobs);
    }),
  ]);

  Future<void> _seeInviter() async {
    final link = _links.invitation.value;
    if (link is! InviteLink) {
      if (_inviter != null) setState(() => _inviter = null);
      return;
    }
    final answer = await FriendService.current?.api.openLink(link.token);
    if (!mounted || _links.invitation.value != link) return;
    if (answer case RequestSuccess<FriendLinkPreview>(:final data)
        when !data.isMine) {
      setState(() => _inviter = data.ownerName);
    }
  }

  // ---------- The ways in ----------

  /// Until then a night is the one that is about to end, not the next.
  static const _nightsEnd = 8;

  bool _isUnderSky = false;

  Future<void> _enterRoster([DutyType? duty]) async {
    if (_isLeaving) return;
    _isLeaving = true;
    unawaited(HapticFeedback.lightImpact());
    final now = _space.readNow();
    final today = AppUtils.calendarDay(now);
    final isLastNight = (duty?.isNight ?? false) && now.hour < _nightsEnd;
    final day = isLastNight ? DutyRoster.dayAfter(today, -1) : today;

    void enter() {
      _store.saveSettings(
        const DutySpaceSettings(role: DutyRole.nurse, opensFirst: true),
      );
      if (duty != null) _store.setDuties({day: duty.id});
      _show(day, today: today);
      MainViewController.showTab(MainViewController.calendar);
    }

    final from = _placeOf(_roster);
    if (from == null || MediaQuery.disableAnimationsOf(context)) {
      enter();
    } else {
      _isUnderSky = true;
      final overlay = Navigator.of(context).overlay!;
      await SkyPassage.play(
        overlay,
        sky: DutySky.at(now),
        from: (rect: from, radius: RosterDoor.radius, isFolded: false),
        enter: enter,
        findGoal: () => _space.findCard?.call(),
      );
      _links.openInvitation();
    }
    if (isLastNight) _offerTonight(duty!, lastNight: day, today: today);
  }

  /// The month of [day], which may not be the one the calendar comes up on.
  void _show(DateTime day, {required DateTime today}) {
    if (DateUtils.isSameMonth(day, today)) return;
    Get.find<CalendarViewController>().showMonth(day);
  }

  /// Before eight in the morning nobody can tell which night is meant.
  void _offerTonight(
    DutyType night, {
    required DateTime lastNight,
    required DateTime today,
  }) => AppUtils.showSnackBar(
    '어젯밤 시작한 ${night.name}로 넣었어요',
    duration: const Duration(seconds: 6),
    mainButton: SnackAction(
      label: '오늘 밤이에요',
      onTap: () {
        if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
        _store.setDuties({lastNight: null, today: night.id});
        if (!DateUtils.isSameMonth(lastNight, today)) {
          Get.find<CalendarViewController>().showMonth(today);
        }
        AppUtils.showSnackBar('오늘 밤 ${night.name}로 바꿨어요');
      },
    ),
  );

  void _enter(int tab, {DutyRole? role, String? words}) {
    if (_isLeaving) return;
    _isLeaving = true;
    unawaited(HapticFeedback.lightImpact());
    if (role == null) {
      FirstStart.current?.settle();
    } else {
      _store.saveSettings(DutySpaceSettings(role: role));
    }
    MainViewController.showTab(tab);
    if (words != null) {
      AppUtils.showSnackBar(words, duration: const Duration(seconds: 4));
    }
  }

  /// Goes where the account's own answer leads.
  void _goAlong() {
    if (_isLeaving) return;
    _isLeaving = true;
    MainViewController.showTab(switch (_store.settings.value.role) {
      DutyRole.nurse || DutyRole.waiting => MainViewController.calendar,
      DutyRole.student || null => MainViewController.events,
    });
  }

  @override
  Future<void> onSignedIn() async {
    setState(() => _isAskingAccount = true);
    // Where it has a role, [FirstStart] hears of it.
    await DutySyncService.current?.sync().timeout(
      const Duration(seconds: 8),
      onTimeout: () {},
    );
    if (mounted) setState(() => _isAskingAccount = false);
  }

  static Rect? _placeOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  // ---------- The page ----------

  static const _maxWidth = 520.0;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) {
        unawaited(SystemNavigator.pop());
      } else if (!_isUnderSky) {
        // Whoever closed this page is still about to open another.
        scheduleMicrotask(_links.openInvitation);
      }
    },
    child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            builder: (context, room) => CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(
                    horizontal: math.max(16, (room.maxWidth - _maxWidth) / 2),
                  ),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: SafeArea(
                      left: false,
                      right: false,
                      child: DutyClock(builder: _page),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _FlyingLogo(entrance: _entrance, place: _logoPlace),
        ],
      ),
    ),
  );

  Widget _page(BuildContext context, DateTime now) {
    final stacks = stacksForText(context);
    final events = SmallDoor(
      who: '간호학생',
      title: '행사와 봉사',
      item: DecorItem.heart,
      kinds: '학술대회, 교육, 서포터즈, 봉사활동',
      glimpses: _events,
      onTap: () => _enter(MainViewController.events, role: DutyRole.student),
    );
    final jobs = SmallDoor(
      who: '취업 준비',
      title: '채용 공고',
      item: DecorItem.chart,
      kinds: '신규부터 경력까지, 전국 병원 공고',
      glimpses: _jobs,
      onTap: () => _enter(
        MainViewController.jobs,
        role: DutyRole.student,
        words: '지원하면 마감, 발표, 면접이 캘린더에 모여요',
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _brand(context),
        const Spacer(flex: 2),
        Rise(
          animation: _entrance,
          // Once the mark has flown past.
          from: .26,
          to: .62,
          child: Obx(
            () => _Head(
              isInvited: _links.invitation.value != null,
              inviter: _inviter,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Rise(
          animation: _entrance,
          from: .3,
          to: .74,
          distance: 26,
          child: RosterDoor(
            key: _roster,
            now: now,
            entrance: _entrance,
            onOpen: _enterRoster,
            onDuty: _enterRoster,
          ),
        ),
        const SizedBox(height: 10),
        Rise(
          animation: _entrance,
          from: .4,
          to: .82,
          distance: 26,
          child: stacks
              ? Column(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    IntrinsicHeight(child: events),
                    IntrinsicHeight(child: jobs),
                  ],
                )
              : IntrinsicHeight(
                  child: Row(
                    spacing: 10,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: events),
                      Expanded(child: jobs),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Rise(
          animation: _entrance,
          from: .48,
          to: .9,
          distance: 26,
          child: WideDoor(
            who: '합격하고 기다려요',
            title: '발령 대기',
            item: DecorItem.stethoscope,
            onTap: () =>
                _enter(MainViewController.calendar, role: DutyRole.waiting),
          ),
        ),
        const SizedBox(height: 6),
        const Spacer(flex: 3),
        Rise(animation: _entrance, from: .64, to: 1, child: _foot(context)),
        const SizedBox(height: 4),
      ],
    );
  }

  /// Where the bar of every tab has it, so that it stays where it is.
  Widget _brand(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: DuitAppBarActions.extent),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _entrance,
            child: Image.asset(
              key: _logo,
              Assets.icons.logo.path,
              width: 16,
              height: 16,
            ),
            builder: (context, child) => Visibility.maintain(
              visible: _entrance.value >= _FlyingLogo.landsAt,
              child: child!,
            ),
          ),
          const SizedBox(width: 7),
          Rise(
            animation: _entrance,
            from: .3,
            to: .6,
            distance: 0,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.8,
              child: Text(
                '듀잇',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.60,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _foot(BuildContext context) {
    final isSignedIn = Get.find<AuthService>().isLoggined();
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FootButton('먼저 둘러보기', onTap: () => _enter(MainViewController.events)),
        if (_isAskingAccount)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '계정에서 근무표를 찾고 있어요',
              style: TextStyle(
                color: context.colors.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else if (!isSignedIn)
          _FootButton(
            '쓰던 계정으로 로그인',
            onTap: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
          ),
      ],
    );
  }
}

/// The question, or whoever sent for the person who has just arrived.
class _Head extends StatelessWidget {
  const _Head({required this.isInvited, required this.inviter});

  final bool isInvited;
  final String? inviter;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (title, note) = !isInvited
        ? ('무엇부터 볼까요?', '고르지 않은 것도 그대로 있어요')
        : (
            inviter == null ? '초대장이 왔어요' : '$inviter님이 초대했어요',
            '오늘 근무를 고르면 초대장을 바로 열어 드려요',
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isInvited) ...[
            inviter == null
                ? const FriendFace.icon(Icons.mail_rounded, size: 56)
                : FriendFace(name: inviter!, size: 56),
            const SizedBox(height: 14),
          ],
          Semantics(
            header: true,
            child: Text(
              AppUtils.keepWords(title),
              semanticsLabel: title,
              style: TextStyle(
                color: colors.text,
                fontSize: 29,
                fontWeight: FontWeight.w800,
                letterSpacing: -.9,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _FootButton extends StatelessWidget {
  const _FootButton(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.secondaryText,
      minimumSize: const Size(44, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      textStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
    ),
    child: Text(label),
  );
}

/// The mark of the splash, on its way to the bar on top.
class _FlyingLogo extends StatelessWidget {
  const _FlyingLogo({required this.entrance, required this.place});

  static const landsAt = .52;

  final Animation<double> entrance;

  /// Where it lands. Unknown until the page is laid out.
  final Rect? place;

  /// As large as the splash has it.
  static const _size = Size(84, 80);

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, room) => AnimatedBuilder(
        animation: entrance,
        builder: (context, _) {
          if (entrance.value >= landsAt) return const SizedBox.shrink();
          final start = Rect.fromCenter(
            center: room.biggest.center(Offset.zero),
            width: _size.width,
            height: _size.height,
          );
          final flown = const Interval(
            0,
            landsAt,
            curve: Cubic(.4, 0, .1, 1),
          ).transform(entrance.value);
          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.lerp(start, place ?? start, flown)!,
                child: Image.asset(
                  Assets.icons.logo.path,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
