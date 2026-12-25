import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/cupertino.dart';

class AppToggleButton extends StatefulWidget {
  final bool checked;
  final Function() onTap;
  final bool enabled;

  /// Shows the pending spinner for a caller that runs the toggle itself, such
  /// as a settings row that owns the tap. When null, the button tracks its
  /// own taps.
  final bool? busy;

  const AppToggleButton({
    super.key,
    required this.checked,
    required this.onTap,
    this.enabled = true,
    this.busy,
  });

  @override
  State<AppToggleButton> createState() => _AppToggleButtonState();
}

class _AppToggleButtonState extends State<AppToggleButton> {
  bool loading = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        if (!widget.enabled) return;
        if (loading) return;
        setState(() {
          loading = true;
        });

        try {
          await widget.onTap();
        } catch (e, st) {
          FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
        } finally {
          if (mounted) {
            setState(() {
              loading = false;
            });
          }
        }
      },
      child: Container(
        width: 44,
        height: 22,
        padding: EdgeInsets.symmetric(horizontal: 1),
        decoration: ShapeDecoration(
          color: widget.enabled
              ? (widget.checked ? AppColors.main : context.colors.muted)
              : context.colors.mutedSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.50),
          ),
        ),
        child: Row(
          mainAxisAlignment: widget.checked
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Container(
              width: 20,
              height: 20,
              padding: EdgeInsets.all(4),
              decoration: ShapeDecoration(
                color: AppColors.white,
                shape: OvalBorder(),
              ),
              child: Center(
                child: Visibility(
                  visible: widget.busy ?? loading,
                  child: CupertinoActivityIndicator(color: AppColors.g06),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
