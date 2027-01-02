import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The way into the assistant beside the main tabs, once the assistant is
/// here: it makes room for itself and pops in.
class AssistantEntrySlot extends StatefulWidget {
  const AssistantEntrySlot({
    super.key,
    required this.visit,
    this.axis = Axis.horizontal,
    this.extent = MainTabBar.extent,
  });

  /// Where the chat opens from: the tab showing when it is pressed.
  final AssistantVisit Function() visit;
  final Axis axis;
  final double extent;

  @override
  State<AssistantEntrySlot> createState() => _AssistantEntrySlotState();
}

class _AssistantEntrySlotState extends State<AssistantEntrySlot> {
  /// Whether the slot has been without its button. The one that comes then
  /// pops up; one that is there from the start, as where the tabs of another
  /// place give way to these, is simply there.
  bool _wasEmpty = false;

  @override
  Widget build(BuildContext context) {
    final service = AssistantService.current;
    if (service == null) return const SizedBox.shrink();
    final horizontal = widget.axis == Axis.horizontal;
    return Obx(() {
      final shown = service.available.value;
      if (!shown) _wasEmpty = true;
      final calling = shown && !service.introduced.value;
      return AppAnimatedSize(
        duration: const Duration(milliseconds: 420),
        curve: AssistantMotion.arrive,
        alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
        child: !shown
            ? const SizedBox.shrink()
            : Padding(
                padding: horizontal
                    ? const EdgeInsets.only(left: MainTabBar.gap)
                    : const EdgeInsets.only(top: MainTabBar.gap),
                child: AssistantEntryButton(
                  extent: widget.extent,
                  calling: calling,
                  pops: _wasEmpty,
                  onPressed: () =>
                      unawaited(service.open(visit: widget.visit())),
                ),
              ),
      );
    });
  }
}

/// A glass button with the assistant looking out of it.
class AssistantEntryButton extends StatefulWidget {
  const AssistantEntryButton({
    super.key,
    required this.onPressed,
    this.calling = false,
    this.pops = true,
    this.extent = MainTabBar.extent,
  });

  final VoidCallback onPressed;

  /// Pops up as it comes, rather than being there at once.
  final bool pops;

  /// As high as the tab bar it sits beside.
  final double extent;

  /// Calls for attention with a ring, before the user has found it.
  final bool calling;

  @override
  State<AssistantEntryButton> createState() => _AssistantEntryButtonState();
}

class _AssistantEntryButtonState extends State<AssistantEntryButton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final Animation<double> _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: .3, end: 1.12), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0), weight: 40),
  ]).animate(CurvedAnimation(parent: _pop, curve: AssistantMotion.press));
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _pop,
    curve: const Interval(0, .6, curve: Curves.easeOut),
  );

  // The face moves for a while after it shows and when it is looked at
  // again, then rests where it is, drawing nothing more.
  Timer? _rest;
  bool _moving = true;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wake(const Duration(seconds: 10));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.pops || AssistantMotion.reduced(context)) {
      _pop.value = 1;
    } else {
      _pop.forward();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _wake(const Duration(seconds: 6));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rest?.cancel();
    _pop.dispose();
    super.dispose();
  }

  void _wake(Duration time) {
    _rest?.cancel();
    if (!_moving && mounted) setState(() => _moving = true);
    _rest = Timer(time, () {
      if (mounted) setState(() => _moving = false);
    });
  }

  void _press() {
    _wake(const Duration(seconds: 4));
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final extent = widget.extent;
    return Semantics(
      button: true,
      label: 'AI 콩이에게 물어보기',
      onTap: _press,
      child: ExcludeSemantics(
        child: Pressable(
          scale: .96,
          onTap: _press,
          child: ScaleTransition(
            scale: _scale,
            child: SizedBox.square(
              dimension: extent,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The face sits over the glass rather than in it, so that
                  // its motion does not redraw the glass.
                  // The same glass as the tab bar it sits beside.
                  GlassFadeTransition(
                    opacity: _opacity,
                    child: DuitGlass(
                      style: DuitGlassStyle.bar,
                      radius: extent / 2,
                      child: SizedBox.square(dimension: extent),
                    ),
                  ),
                  FadeTransition(
                    opacity: _opacity,
                    child: TickerMode(
                      enabled: _moving,
                      child: AssistantFace(
                        size: extent * .74,
                        halo: widget.calling && _moving,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Points out the way into the assistant the first time, just above it: for
/// the main screen's floating slot, at its bottom right.
class AssistantCoachSlot extends StatelessWidget {
  const AssistantCoachSlot({super.key, required this.visit});

  final AssistantVisit Function() visit;

  @override
  Widget build(BuildContext context) {
    final service = AssistantService.current;
    if (service == null) return const SizedBox.shrink();
    return Obx(() {
      final shown = service.available.value && !service.introduced.value;
      return AnimatedSwitcher(
        duration: AssistantMotion.reduced(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .2),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: shown
            ? AssistantCoach(
                key: const ValueKey('coach'),
                onOpen: () => unawaited(service.open(visit: visit())),
                onClose: service.markIntroduced,
              )
            : const SizedBox.shrink(),
      );
    });
  }
}

/// A dark bubble pointing down at the assistant's button. It bobs a few times
/// and then rests: it may be there for days, and every frame of it has the
/// whole screen drawn anew.
class AssistantCoach extends StatefulWidget {
  const AssistantCoach({
    super.key,
    required this.onOpen,
    required this.onClose,
  });

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  State<AssistantCoach> createState() => _AssistantCoachState();
}

class _AssistantCoachState extends State<AssistantCoach>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  Timer? _start;

  static const _bobs = 3;
  bool _bobbed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AssistantMotion.reduced(context)) {
      _start?.cancel();
      _bob.stop();
      return;
    }
    if (_bob.isAnimating || _bobbed) return;
    _bobbed = true;
    _start = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) _bob.repeat(reverse: true, count: _bobs * 2);
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final surface = colors.toast;
    final bubble = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.only(left: 14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 30,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Semantics(
                  button: true,
                  child: GestureDetector(
                    onTap: widget.onOpen,
                    child: const Text(
                      '궁금한 건 AI 콩이에게 물어보세요',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '안내 닫기',
                onPressed: widget.onClose,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Color(0xFFD1D5DB),
                ),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
        // The tail points at the middle of the button below.
        Positioned(
          right: MainTabBar.extent / 2 - 8,
          bottom: -5,
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: const BorderRadius.only(
                  bottomRight: Radius.circular(3),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return Arrive(
      delay: const Duration(milliseconds: 1200),
      rise: 18,
      duration: const Duration(milliseconds: 800),
      child: AnimatedBuilder(
        animation: _bob,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -4 * Curves.easeInOut.transform(_bob.value)),
          child: child,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(320, MediaQuery.sizeOf(context).width - 32),
          ),
          child: bubble,
        ),
      ),
    );
  }
}
