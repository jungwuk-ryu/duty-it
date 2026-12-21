import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Where a question is written, with the button that sends it, or that
/// stops the answer coming.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required this.onStop,
    this.working = false,
    this.stopping = false,
    this.placeholder = defaultPlaceholder,
    this.hints = const [],
    this.maxChars = 2000,
  });

  static const defaultPlaceholder = '듀잇 AI에게 물어보세요';

  /// Questions to try, taking turns in the empty field before anything is
  /// asked.
  static const exampleHints = [
    '서울 신규 간호사 공고 찾아줘',
    '이번 주말 간호 세미나 있어?',
    '수액 주입 속도 계산해줘',
    '국시 O/X 퀴즈 내줘',
  ];

  /// Height of the field with one line in it.
  static const height = 54.0;

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Sends the question. False when it could not go now: the text stays.
  final bool Function(String text) onSend;
  final VoidCallback onStop;

  /// An answer is coming: the button stops it.
  final bool working;

  /// The answer was asked to stop, and has not yet.
  final bool stopping;
  final String placeholder;

  /// Shown in turn in the empty field, in place of [placeholder].
  final List<String> hints;

  /// The longest question the server takes, in UTF-16 code units as it
  /// counts them.
  final int maxChars;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  static const _hintEvery = Duration(milliseconds: 2800);

  Timer? _hintTimer;
  int _hint = 0;
  bool _empty = true;
  bool _hasText = false;
  bool _focused = false;
  int _length = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    widget.focusNode.addListener(_onFocus);
    _readText();
    _focused = widget.focusNode.hasFocus;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncHints();
  }

  @override
  void didUpdateWidget(ChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
      _readText();
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
      _focused = widget.focusNode.hasFocus;
    }
    if (!listEquals(oldWidget.hints, widget.hints)) _hint = 0;
    _syncHints();
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    widget.controller.removeListener(_onText);
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _readText() {
    final text = widget.controller.text;
    _empty = text.isEmpty;
    _hasText = text.trim().isNotEmpty;
    _length = text.length;
  }

  bool get _counting => _length >= widget.maxChars * .9;

  void _onText() {
    final before = (_empty, _hasText, _counting, _counting ? _length : 0);
    _readText();
    final after = (_empty, _hasText, _counting, _counting ? _length : 0);
    if (before != after && mounted) setState(() {});
    _syncHints();
  }

  void _onFocus() {
    final focused = widget.focusNode.hasFocus;
    if (focused != _focused && mounted) setState(() => _focused = focused);
  }

  bool get _rotating =>
      widget.hints.length > 1 &&
      !widget.working &&
      _empty &&
      !AssistantMotion.reduced(context);

  void _syncHints() {
    if (!mounted) return;
    if (!_rotating) {
      _hintTimer?.cancel();
      _hintTimer = null;
      return;
    }
    _hintTimer ??= Timer.periodic(_hintEvery, (_) {
      if (!mounted) return;
      setState(() => _hint = (_hint + 1) % widget.hints.length);
    });
  }

  void _send() {
    final text = widget.controller.text;
    if (text.trim().isEmpty || widget.working) return;
    HapticFeedback.lightImpact();
    if (!widget.onSend(text)) return;
    widget.controller.clear();
    widget.focusNode.unfocus();
  }

  void _stop() {
    if (widget.stopping) return;
    HapticFeedback.mediumImpact();
    widget.onStop();
  }

  String get _placeholder {
    if (widget.working) return '답을 쓰는 중이에요';
    if (widget.hints.isEmpty) return widget.placeholder;
    return widget.hints[_hint % widget.hints.length];
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final opaque = DuitGlass.prefersOpaque(context);
    final reduced = AssistantMotion.reduced(context);
    final textStyle = TextStyle(fontSize: 15, height: 1.4, color: colors.text);

    final field = TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      minLines: 1,
      maxLines: 6,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      inputFormatters: [_Utf16Limit(widget.maxChars)],
      cursorColor: colors.accent,
      style: textStyle,
      // A touch anywhere but the field puts the keyboard away.
      onTapOutside: (_) => widget.focusNode.unfocus(),
      // The words drawn below stand in for the hint; this one is read out.
      decoration: InputDecoration.collapsed(
        hintText: widget.placeholder,
        hintStyle: textStyle.copyWith(color: Colors.transparent),
      ).copyWith(hintMaxLines: 1),
    );

    final placeholder = IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: _empty ? 1 : 0,
          duration: Duration(milliseconds: _empty ? 180 : 0),
          child: RisingSwitcher(
            duration: const Duration(milliseconds: 500),
            child: Text(
              _placeholder,
              key: ValueKey(_placeholder),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle.copyWith(color: colors.muted),
            ),
          ),
        ),
      ),
    );

    final row = Padding(
      padding: const EdgeInsets.fromLTRB(18, 5, 5, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11.5),
              child: Stack(
                children: [
                  Positioned(left: 0, right: 0, top: 0, child: placeholder),
                  field,
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _ComposerButton(
            working: widget.working,
            stopping: widget.stopping,
            enabled: _hasText,
            onSend: _send,
            onStop: _stop,
          ),
        ],
      ),
    );

    final fill = opaque
        ? colors.surface
        : colors.surface.withValues(alpha: colors.dark ? .84 : .86);
    Widget surface = ColoredBox(color: fill, child: row);
    if (!opaque) {
      surface = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: surface,
      );
    }

    final ring = colors.accent;
    final pill = AnimatedContainer(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      constraints: const BoxConstraints(minHeight: ChatComposer.height),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        boxShadow: [
          BoxShadow(
            color: ring.withValues(alpha: _focused ? .12 : 0),
            spreadRadius: 4,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: colors.dark ? .4 : .1),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        border: Border.all(
          color: _focused
              ? ring.withValues(alpha: .45)
              : colors.text.withValues(alpha: colors.dark ? .14 : .08),
        ),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(27), child: surface),
    );

    return TextFieldTapRegion(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: AssistantMotion.arrive,
            alignment: Alignment.bottomCenter,
            child: _counting
                ? Padding(
                    padding: const EdgeInsets.only(right: 14, bottom: 6),
                    child: Text(
                      '${_format(_length)} / ${_format(widget.maxChars)}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _length >= widget.maxChars
                            ? colors.tone('danger').$1
                            : colors.muted,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          pill,
        ],
      ),
    );
  }

  static String _format(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}

/// Sends, or stops what is coming.
class _ComposerButton extends StatelessWidget {
  const _ComposerButton({
    required this.working,
    required this.stopping,
    required this.enabled,
    required this.onSend,
    required this.onStop,
  });

  final bool working;
  final bool stopping;
  final bool enabled;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 260);

    final Color background;
    final List<BoxShadow> shadows;
    if (working) {
      background = colors.strong;
      shadows = const [];
    } else if (enabled) {
      background = colors.accent;
      shadows = [
        BoxShadow(
          color: colors.accent.withValues(alpha: .35),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
    } else {
      background = colors.fill;
      shadows = const [];
    }

    final icon = working
        ? AnimatedOpacity(
            key: const ValueKey('stop'),
            opacity: stopping ? .45 : 1,
            duration: duration,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: colors.onStrong,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          )
        : Icon(
            Icons.arrow_upward_rounded,
            key: const ValueKey('send'),
            size: 22,
            color: enabled ? Colors.white : colors.disabled,
          );

    return Semantics(
      button: true,
      enabled: working ? !stopping : enabled,
      label: working ? '답 멈추기' : '보내기',
      child: ExcludeSemantics(
        child: Pressable(
          scale: .9,
          onTap: working ? onStop : (enabled ? onSend : null),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
              boxShadow: shadows,
            ),
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: AssistantMotion.arrive,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: Tween(begin: .4, end: 1.0).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps a question within what the server takes, counted in UTF-16 code
/// units as it counts them, never cutting a character in two. What was typed
/// or pasted is cut short, not what was already written, and text still
/// being composed is left alone until it is.
class _Utf16Limit extends TextInputFormatter {
  _Utf16Limit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= max) return newValue;
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    // What came in: the part where the two differ.
    final old = oldValue.text;
    final shorter = math.min(old.length, text.length);
    var head = 0;
    while (head < shorter && old.codeUnitAt(head) == text.codeUnitAt(head)) {
      head++;
    }
    var tail = 0;
    while (tail < shorter - head &&
        old.codeUnitAt(old.length - 1 - tail) ==
            text.codeUnitAt(text.length - 1 - tail)) {
      tail++;
    }
    final room = max - head - tail;
    if (room < 0) {
      // Already longer than the limit, which went down: keep the start.
      final end = _cut(text, max);
      return TextEditingValue(
        text: text.substring(0, end),
        selection: TextSelection.collapsed(
          offset: newValue.selection.baseOffset.clamp(0, end),
        ),
      );
    }
    final keep = _cut(text.substring(head), room);
    return TextEditingValue(
      text: text.substring(0, head + keep) + text.substring(text.length - tail),
      selection: TextSelection.collapsed(offset: head + keep),
    );
  }

  /// How much of [text] fits in [length] units without splitting a pair.
  static int _cut(String text, int length) {
    if (length <= 0) return 0;
    if (length >= text.length) return text.length;
    final unit = text.codeUnitAt(length - 1);
    return unit >= 0xD800 && unit <= 0xDBFF ? length - 1 : length;
  }
}
