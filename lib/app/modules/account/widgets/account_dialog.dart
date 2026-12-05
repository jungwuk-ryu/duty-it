import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';

/// Asks before an account change, such as logging out, and stays open, busy,
/// while it runs.
class AccountDialog extends StatefulWidget {
  final String title;
  final String content;
  final String actionText;

  /// Makes the change; true once it has, when the app restarts and takes the
  /// dialog with it. On false or an error the dialog can be used again.
  final Future<bool> Function() action;

  const AccountDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actionText,
    required this.action,
  });

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    var done = false;
    try {
      done = await widget.action();
    } finally {
      // A finished change stays busy until the restart replaces the dialog,
      // rather than offering the action again in the meantime.
      if (!done && mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dialog = Dialog(
      constraints: const BoxConstraints(maxWidth: 320),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                      _keepWords(widget.title),
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _keepWords(widget.content),
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppNormalButton(
                  text: widget.actionText,
                  loading: _busy,
                  onTap: _confirm,
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: colors.secondaryText,
                  ),
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('취소'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return PopScope(
      // A change under way cannot be called back by a back gesture or a tap
      // outside, either.
      canPop: !_busy,
      child: _ScaleIn(child: dialog),
    );
  }
}

// Korean wraps between any two syllables by default, leaving a word split
// over two lines. Joining each word's syllables wraps lines at spaces only.
String _keepWords(String text) =>
    text.split(' ').map((word) => word.characters.join('\u2060')).join(' ');

/// Grows the dialog slightly into place as it fades in, and shrinks it back
/// as it fades out.
class _ScaleIn extends StatelessWidget {
  const _ScaleIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Transform.scale(
        scale: ui.lerpDouble(
          .94,
          1,
          Curves.easeOutCubic.transform(animation.value),
        )!,
        child: child,
      ),
      child: child,
    );
  }
}
