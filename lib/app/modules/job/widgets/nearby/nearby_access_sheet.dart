import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the person has to turn on in the phone's settings.
enum NearbyAccessFix {
  /// The app's own access to location.
  appPermission,

  /// Location for the whole phone.
  locationService,
}

/// Sends the person to the phone's settings when only they can let the app
/// use location, showing the very switch to change there.
class NearbyAccessSheet extends StatelessWidget {
  const NearbyAccessSheet({super.key, required this.fix});

  final NearbyAccessFix fix;

  /// Whether the person chose to open the settings.
  static Future<bool> show(NearbyAccessFix fix) async =>
      await showDuitBottomSheet<bool>(
        context: Get.context!,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => NearbyAccessSheet(fix: fix),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final demo = _Demo.of(fix, Theme.of(context).platform);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppBottomSheetHandle(),
            _SettingsDemo(demo: demo),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text(
                switch (fix) {
                  NearbyAccessFix.appPermission => '위치 접근이 꺼져 있어요',
                  NearbyAccessFix.locationService => '위치 서비스가 꺼져 있어요',
                },
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '설정에서 ${demo.change}고 돌아오면\n바로 내 주변 공고를 보여드려요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 24),
            AppNormalButton(
              text: '설정 열기',
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: colors.muted,
              ),
              child: const Text(
                '다음에 할게요',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The settings screen the person will see, in the phone's own words.
class _Demo {
  const _Demo({
    required this.path,
    required this.change,
    this.ownApp = true,
    this.heading,
    this.options = const [],
    this.from = 0,
    this.to = 0,
    this.toggle,
  });

  factory _Demo.of(NearbyAccessFix fix, TargetPlatform platform) {
    final apple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    return switch ((fix, apple)) {
      (NearbyAccessFix.appPermission, true) => const _Demo(
        path: ['듀잇', '위치'],
        heading: '위치 접근 허용',
        options: ['안 함', '다음번에 묻기 또는 내가 공유할 때', '앱을 사용하는 동안'],
        to: 2,
        change: '‘앱을 사용하는 동안’을 고르',
      ),
      (NearbyAccessFix.appPermission, false) => const _Demo(
        path: ['듀잇', '권한', '위치'],
        heading: '이 앱의 위치 액세스 권한',
        options: ['앱 사용 중에만 허용', '항상 확인', '허용 안함'],
        from: 2,
        change: '‘앱 사용 중에만 허용’을 고르',
      ),
      (NearbyAccessFix.locationService, true) => const _Demo(
        path: ['개인정보 보호 및 보안', '위치 서비스'],
        ownApp: false,
        toggle: '위치 서비스',
        change: '‘위치 서비스’를 켜',
      ),
      (NearbyAccessFix.locationService, false) => const _Demo(
        path: ['위치'],
        ownApp: false,
        toggle: '위치 사용',
        change: '‘위치 사용’을 켜',
      ),
    };
  }

  /// Where the screen is, from the app's or the phone's settings.
  final List<String> path;

  /// Whether the path starts at this app's own settings.
  final bool ownApp;

  /// What to do there, to finish '설정에서 …고 돌아오면'.
  final String change;

  final String? heading;
  final List<String> options;

  /// The option chosen now, and the one to choose.
  final int from;
  final int to;

  /// The switch to turn on, in place of options.
  final String? toggle;
}

/// A small copy of the settings screen, where a finger makes the change
/// once and again; held still on the changed screen when motion is off.
class _SettingsDemo extends StatefulWidget {
  const _SettingsDemo({required this.demo});

  final _Demo demo;

  @override
  State<_SettingsDemo> createState() => _SettingsDemoState();
}

class _SettingsDemoState extends State<_SettingsDemo>
    with SingleTickerProviderStateMixin {
  static const _rowHeight = 46.0;

  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.of(context);
    _still = media.disableAnimations || media.accessibleNavigation;
    if (_still) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final demo = widget.demo;
    return Semantics(
      label: '설정 › ${demo.path.join(' › ')}에서 ${demo.change}는 모습',
      image: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Path(demo: demo),
            if (demo.heading case final heading?) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  heading,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ] else
              const SizedBox(height: 12),
            // As large as the rows have room for.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2,
              child: AnimatedBuilder(
                animation: _loop,
                builder: (context, _) =>
                    _screen(_Moment.at(_loop.value, _still)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _screen(_Moment moment) {
    final colors = context.colors;
    final demo = widget.demo;
    final apple = Theme.of(context).platform == TargetPlatform.iOS;
    final toggle = demo.toggle;
    final rows = toggle != null ? 1 : demo.options.length;
    final target = toggle != null ? 0 : demo.to;
    final chosen = moment.changed ? demo.to : demo.from;
    final glow = Color.lerp(
      colors.surface,
      colors.accentSurface,
      moment.changedAmount,
    )!;

    // The finger may reach past the screen's edge, so it sits outside it.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows; i++)
                Container(
                  height: _rowHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: i == target ? glow : null,
                    border: i == rows - 1
                        ? null
                        : Border(bottom: BorderSide(color: colors.border)),
                  ),
                  child: toggle != null
                      ? _ToggleRow(label: toggle, on: moment.changedAmount)
                      : _OptionRow(
                          label: demo.options[i],
                          chosen: i == chosen,
                          apple: apple,
                        ),
                ),
            ],
          ),
        ),
        Positioned(
          top: target * _rowHeight + _rowHeight / 2 - 3,
          right: toggle != null ? 21 : (apple ? 48 : 24),
          child: _Finger(moment: moment),
        ),
      ],
    );
  }
}

/// Where the finger and the change are, at one point of the loop.
class _Moment {
  const _Moment({
    required this.finger,
    required this.press,
    required this.ripple,
    required this.changedAmount,
  });

  factory _Moment.at(double t, bool still) {
    if (still) {
      return const _Moment(finger: 1, press: 0, ripple: 0, changedAmount: 1);
    }
    double span(double from, double to) =>
        ((t - from) / (to - from)).clamp(0.0, 1.0);
    final arrive = Curves.easeOutCubic.transform(span(.04, .28));
    final leave = span(.56, .70);
    final press = t < .36 ? span(.30, .36) : 1 - span(.36, .44);
    final change = t < .90
        ? Curves.easeOutCubic.transform(span(.34, .44))
        : 1 - span(.90, .98);
    return _Moment(
      finger: arrive * (1 - leave),
      press: press,
      ripple: t < .34 ? 0 : span(.34, .56),
      changedAmount: change,
    );
  }

  /// How much of the finger shows, and how far it has come.
  final double finger;

  /// How far the finger presses down.
  final double press;

  /// How far the ring from the tap has spread, or 0 before it.
  final double ripple;

  /// How far the screen has changed to the new choice.
  final double changedAmount;

  bool get changed => changedAmount >= .5;
}

class _Finger extends StatelessWidget {
  const _Finger({required this.moment});

  final _Moment moment;

  static const double _size = 26;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    final ripple = moment.ripple;
    return SizedBox.square(
      dimension: _size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (ripple > 0 && ripple < 1)
            Positioned(
              left: _size * .44 - 18 * ripple,
              top: 3 - 18 * ripple,
              child: Container(
                width: 36 * ripple,
                height: 36 * ripple,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: .5 * (1 - ripple)),
                    width: 2,
                  ),
                ),
              ),
            ),
          Opacity(
            opacity: moment.finger,
            child: Transform.translate(
              offset: Offset(10, 14) * (1 - moment.finger),
              child: Transform.scale(
                scale: 1 - .14 * moment.press,
                alignment: Alignment.topCenter,
                child: Icon(
                  Icons.touch_app_rounded,
                  size: _size,
                  color: accent,
                  shadows: [
                    Shadow(color: context.colors.surface, blurRadius: 6),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Path extends StatelessWidget {
  const _Path({required this.demo});

  final _Demo demo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      color: colors.secondaryText,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: demo.ownApp
              ? Assets.icons.appIcon.image(width: 20, height: 20)
              : Container(
                  width: 20,
                  height: 20,
                  color: colors.muted,
                  child: Icon(
                    Icons.settings_rounded,
                    size: 14,
                    color: colors.surface,
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                for (var i = 0; i < demo.path.length; i++) ...[
                  if (i > 0)
                    TextSpan(
                      text: '  ›  ',
                      style: TextStyle(color: colors.disabled),
                    ),
                  TextSpan(
                    text: demo.path[i],
                    style: i == demo.path.length - 1
                        ? TextStyle(color: colors.text)
                        : null,
                  ),
                ],
              ],
            ),
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.chosen,
    required this.apple,
  });

  final String label;
  final bool chosen;

  /// iOS marks the choice with a check after it; Android with a radio
  /// before it.
  final bool apple;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Expanded(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.text,
          fontSize: 13.5,
          fontWeight: chosen ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
    if (apple) {
      return Row(
        children: [
          text,
          const SizedBox(width: 8),
          SizedBox.square(
            dimension: 18,
            child: chosen
                ? Icon(Icons.check_rounded, size: 18, color: colors.accent)
                : null,
          ),
        ],
      );
    }
    return Row(
      children: [
        Container(
          width: 18,
          height: 18,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: chosen ? colors.accent : colors.disabled,
              width: 2,
            ),
          ),
          child: chosen
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.accent,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 12),
        text,
      ],
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.on});

  final String label;

  /// How far the switch has gone on, from 0 to 1.
  final double on;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: colors.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          width: 40,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Color.lerp(colors.disabled, colors.positive, on),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Align(
            alignment: Alignment.lerp(
              Alignment.centerLeft,
              Alignment.centerRight,
              on,
            )!,
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
