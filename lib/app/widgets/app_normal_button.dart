import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppNormalButton extends StatefulWidget {
  final String text;

  /// What a screen reader says in place of [text].
  final String? semanticLabel;
  final Function() onTap;
  final Color? color;
  final double width;
  final bool enabled;

  /// Shows progress in place of the label, at the same size, and ignores
  /// taps while the work the button started is under way.
  final bool loading;

  const AppNormalButton({
    super.key,
    required this.text,
    this.semanticLabel,
    required this.onTap,
    this.width = double.infinity,
    this.color,
    this.enabled = true,
    this.loading = false,
  });

  @override
  State<AppNormalButton> createState() => _AppNormalButtonState();
}

class _AppNormalButtonState extends State<AppNormalButton> {
  static const _morph = Duration(milliseconds: 200);

  bool isCallbackRunning = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              tap();
              return null;
            },
          ),
        },
        child: TapScale(
          child: GestureDetector(
            onTap: enabled ? tap : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              width: widget.width,
              padding: EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: enabled
                    ? widget.color ?? AppColors.main
                    : context.colors.mutedSurface,
                borderRadius: BorderRadius.circular(8),
                border: _focused
                    ? Border.all(color: AppColors.white, width: 2)
                    : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The label keeps the button's size, and names it to screen
                  // readers, while progress shows in its place.
                  AnimatedOpacity(
                    opacity: widget.loading ? 0 : 1,
                    duration: _morph,
                    alwaysIncludeSemantics: true,
                    child: Text(
                      widget.text,
                      semanticsLabel: widget.semanticLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: enabled
                            ? AppColors.white
                            : context.colors.disabled,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.20,
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: _morph,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween(begin: .8, end: 1.0).animate(animation),
                        child: child,
                      ),
                    ),
                    child: widget.loading
                        ? const SizedBox.square(
                            key: ValueKey(true),
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              strokeCap: StrokeCap.round,
                              color: AppColors.white,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tap() async {
    if (!widget.enabled || widget.loading || isCallbackRunning) return;
    isCallbackRunning = true;

    try {
      await widget.onTap();
    } catch (e, st) {
      if (kDebugMode) {
        print("앱 버튼 클릭 callback 실행 중 오류 발생: $e\n$st");
      }

      AppUtils.showSnackBar('오류가 발생했어요. 다시 시도해주세요\n');
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: "앱 버튼 클릭 callback 실행 중 오류 발생",
      );
    } finally {
      isCallbackRunning = false;
    }
  }
}
