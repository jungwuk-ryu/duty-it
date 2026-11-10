import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class AppNormalButton extends StatefulWidget {
  final String text;
  final Function() onTap;
  final Color? color;
  final double width;
  final bool enabled;

  const AppNormalButton({
    super.key,
    required this.text,
    required this.onTap,
    this.width = double.infinity,
    this.color,
    this.enabled = true,
  });

  @override
  State<AppNormalButton> createState() => _AppNormalButtonState();
}

class _AppNormalButtonState extends State<AppNormalButton> {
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
              child: Text(
                widget.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: enabled ? AppColors.white : context.colors.disabled,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  height: 1.20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tap() async {
    if (!widget.enabled || isCallbackRunning) return;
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
