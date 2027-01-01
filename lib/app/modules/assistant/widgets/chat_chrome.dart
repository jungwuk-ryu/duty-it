import 'dart:async';

import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The top of the chat: a way out, the assistant's name with what is left
/// of today's questions, and a way to what it remembers.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.subtitle,
    this.onMore,
  });

  /// From the bottom of the status bar to the bottom of the header.
  static const extent = DuitAppBarActions.extent + 12;

  /// It is the first of the chat to arrive.
  static const _order = 0;

  final String title;
  final String? subtitle;
  final VoidCallback onClose;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final top = MediaQuery.paddingOf(context).top;
    Widget button({
      required String tooltip,
      required IconData icon,
      required VoidCallback? onPressed,
    }) => FluidEntrance.glass(
      order: _order,
      child: DuitAppBarActions(
        children: [
          IconButton(
            tooltip: tooltip,
            onPressed: onPressed,
            icon: Icon(icon, size: 26, color: colors.text),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(DuitAppBarActions.buttonExtent),
            ),
          ),
        ],
      ),
    );
    final subtitle = this.subtitle;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top + 6, 16, 6),
      child: Row(
        children: [
          button(
            tooltip: '닫기',
            icon: Icons.keyboard_arrow_down_rounded,
            onPressed: onClose,
          ),
          Expanded(
            child: FluidEntrance(
              order: _order,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                    AppAnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      alignment: Alignment.center,
                      curve: AssistantMotion.arrive,
                      child: RisingSwitcher(
                        alignment: Alignment.center,
                        child: subtitle == null
                            ? const SizedBox(key: ValueKey(''), width: 0)
                            : Semantics(
                                key: ValueKey(subtitle),
                                liveRegion: true,
                                child: Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.4,
                                    fontWeight: FontWeight.w600,
                                    color: colors.icon,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onMore != null)
            button(
              tooltip: '기억과 설정',
              icon: Icons.more_horiz_rounded,
              onPressed: onMore,
            )
          else
            const SizedBox(width: DuitAppBarActions.extent),
        ],
      ),
    );
  }
}

/// A short note at the bottom of the chat, with a button when one is given:
/// a check when it confirms what the user did, otherwise an `i`.
class ChatToastHost extends StatefulWidget {
  const ChatToastHost({super.key});

  @override
  State<ChatToastHost> createState() => ChatToastHostState();
}

class ChatToastHostState extends State<ChatToastHost> {
  _Toast? _current;
  Timer? _timer;
  int _serial = 0;

  void show(
    String message, {
    String? action,
    VoidCallback? onAction,
    bool done = false,
  }) {
    if (!mounted || message.trim().isEmpty) return;
    _timer?.cancel();
    final withAction = action != null && onAction != null;
    setState(() {
      _current = _Toast(
        ++_serial,
        message,
        withAction ? action : null,
        withAction ? onAction : null,
        done: done,
      );
    });
    _timer = Timer(
      withAction
          ? const Duration(milliseconds: 4500)
          : const Duration(milliseconds: 2600),
      hide,
    );
  }

  void hide() {
    _timer?.cancel();
    if (mounted && _current != null) setState(() => _current = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return AnimatedSwitcher(
      duration: AssistantMotion.reduced(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      switchInCurve: AssistantMotion.arrive,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .35),
            end: Offset.zero,
          ).animate(animation),
          child: ScaleTransition(
            scale: Tween(begin: .96, end: 1.0).animate(animation),
            child: child,
          ),
        ),
      ),
      child: current == null
          ? const SizedBox.shrink(key: ValueKey(0))
          : Padding(
              key: ValueKey(current.serial),
              padding: const EdgeInsets.only(bottom: 10),
              child: _ToastPill(
                toast: current,
                onDismiss: hide,
                onAction: () {
                  hide();
                  current.onAction?.call();
                },
              ),
            ),
    );
  }
}

class _Toast {
  const _Toast(
    this.serial,
    this.message,
    this.action,
    this.onAction, {
    required this.done,
  });

  final int serial;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  /// The note confirms that something was done, rather than telling of a
  /// problem or a limit.
  final bool done;
}

class _ToastPill extends StatelessWidget {
  const _ToastPill({
    required this.toast,
    required this.onDismiss,
    required this.onAction,
  });

  final _Toast toast;
  final VoidCallback onDismiss;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final action = toast.action;
    return Semantics(
      liveRegion: true,
      container: true,
      child: GestureDetector(
        onTap: onDismiss,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420, minHeight: 40),
          padding: EdgeInsets.fromLTRB(14, 8, action == null ? 16 : 6, 8),
          decoration: BoxDecoration(
            color: colors.toast,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                toast.done ? Icons.check_rounded : Icons.info_outline_rounded,
                size: 16,
                color: colors.toastAccent,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  toast.message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 4),
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.toastAccent,
                    minimumSize: const Size(44, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      // A button's own style replaces the theme's font.
                      fontFamily: FontFamily.pretendard,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: Text(action),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Takes the chat down to what was said last, when it is out of sight.
class ScrollDownButton extends StatelessWidget {
  const ScrollDownButton({
    super.key,
    required this.visible,
    required this.onPressed,
    this.writing = false,
  });

  final bool visible;
  final VoidCallback onPressed;

  /// An answer is still being written down there.
  final bool writing;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 260),
      switchInCurve: AssistantMotion.arrive,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => GlassFadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: .8, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: !visible
          ? const SizedBox(key: ValueKey('none'))
          : Padding(
              key: const ValueKey('down'),
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                button: true,
                label: writing ? '맨 아래로, 답을 쓰는 중' : '맨 아래로',
                onTap: onPressed,
                child: ExcludeSemantics(
                  child: GestureDetector(
                    onTap: onPressed,
                    child: DuitGlass(
                      radius: 22,
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.arrow_downward_rounded,
                          size: 20,
                          color: writing ? colors.accent : colors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
