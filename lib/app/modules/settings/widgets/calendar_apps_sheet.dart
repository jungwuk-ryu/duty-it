import 'dart:async';
import 'dart:io';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/ios_version.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/numbered_step.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The calendars most keep their days in.
enum CalendarApp {
  apple('애플 캘린더', Color(0xFFFF3B30)),
  samsung('삼성 캘린더', Color(0xFF1B62D9)),
  google('구글 캘린더', Color(0xFF4285F4)),
  naver('네이버 캘린더', Color(0xFF03C75A));

  const CalendarApp(this.label, this.color);

  final String label;
  final Color color;

  /// Those people have on this phone.
  static List<CalendarApp> on(
    TargetPlatform platform, {
    bool isGalaxy = false,
  }) => [
    if (platform == TargetPlatform.iOS) apple,
    if (isGalaxy) samsung,
    google,
    naver,
  ];

  /// Whether [calendar] of the phone is certainly from it.
  bool holds(Calendar calendar) {
    final account = '${calendar.accountName} ${calendar.accountType}'
        .toLowerCase();
    return switch (this) {
      apple => account.contains('icloud'),
      samsung => account.contains('com.osp.app.signin'),
      google =>
        account.contains('com.google') ||
            account.contains('gmail') ||
            // An iPhone calls the account what its owner does, but the main
            // calendar in there has the address for a name.
            calendar.name.toLowerCase().endsWith('@gmail.com'),
      naver => account.contains('naver') || account.contains('네이버'),
    };
  }
}

/// How a calendar comes onto the phone, from where it shows in Duit.
abstract final class CalendarAppGuide {
  static const naverServer = 'caldav.calendar.naver.com';

  /// Empty where there is nothing to be done, or nothing that can be.
  static List<String> steps(
    CalendarApp app, {
    TargetPlatform? platform,
    String? systemVersion,
  }) {
    if ((platform ?? defaultTargetPlatform) != TargetPlatform.iOS) {
      return switch (app) {
        CalendarApp.google => const [
          '폰 설정의 계정에서 Google을 열어요.',
          '계정 동기화에서 ‘캘린더’를 켜요.',
        ],
        _ => const [],
      };
    }
    final version = iosVersionOf(
      systemVersion ?? Platform.operatingSystemVersion,
    );
    // As Apple's guide for each has it: iOS 18 put what belongs to an app under
    // ‘앱’, and iOS 26 renamed the rest and may ask for an address first.
    final isNew = version >= 26;
    final accounts = isNew ? '캘린더 계정' : '계정';
    final open = version >= 18
        ? '아이폰 설정에서 ‘앱’ › ‘캘린더’ › ‘$accounts’을 열어요.'
        : '아이폰 설정에서 ‘캘린더’ › ‘$accounts’을 열어요.';
    final add = isNew
        ? '‘계정 추가’를 눌러요. 이메일을 물으면 ‘목록에서 선택’을 눌러요.'
        : '‘계정 추가’를 눌러요.';
    return switch (app) {
      CalendarApp.google => [open, add, 'Google을 골라 로그인하고, ‘캘린더’를 켜 둔 채 저장해요.'],
      CalendarApp.naver => [
        open,
        add,
        isNew
            ? '‘다른 계정 추가’ › ‘CalDAV 계정’을 눌러요.'
            : '‘기타’ › ‘CalDAV 계정 추가’를 눌러요.',
        '서버에는 아래 주소를, 사용자 이름과 암호에는 네이버 아이디와 비밀번호를 적어요.',
      ],
      _ => const [],
    };
  }
}

/// The row that leads to [CalendarAppsSheet].
class CalendarAppsTile extends StatelessWidget {
  const CalendarAppsTile({super.key});

  @override
  Widget build(BuildContext context) => SettingsTile(
    icon: Icons.add_rounded,
    title: '찾는 캘린더가 없나요?',
    // Those that may be missing on either system.
    subtitle: '네이버 · 구글',
    trailing: const SettingsChevron(),
    onTap: () => unawaited(CalendarAppsSheet.show(context)),
  );
}

/// Tells for each calendar people use whether the phone has it, and how it
/// gets there. Only what the phone has can show in Duit.
class CalendarAppsSheet extends StatefulWidget {
  const CalendarAppsSheet({
    super.key,
    this.isGalaxy = false,
    this.systemVersion,
  });

  /// Whether the phone has Samsung's.
  final bool isGalaxy;

  /// What an iPhone calls its system, for a test.
  @visibleForTesting
  final String? systemVersion;

  static Future<void> show(BuildContext context) async {
    final isGalaxy = await Get.find<CalendarService>().isGalaxy();
    if (!context.mounted) return;
    await ConditionSheet.show(
      context,
      (_) => CalendarAppsSheet(isGalaxy: isGalaxy),
    );
  }

  @override
  State<CalendarAppsSheet> createState() => _CalendarAppsSheetState();
}

class _CalendarAppsSheetState extends State<CalendarAppsSheet> {
  final _phone = Get.find<CalendarService>();
  late final _backToApp = AppLifecycleListener(onResume: _look);

  /// Null until the phone has told, which it may not do.
  List<Calendar>? _calendars;
  CalendarApp? _opened;

  @override
  void initState() {
    super.initState();
    _backToApp;
    unawaited(_look());
  }

  @override
  void dispose() {
    _backToApp.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    try {
      final calendars = await _phone.checkPermission()
          ? await _phone.getCalendars()
          : null;
      if (!mounted) return;
      final before = _calendars;
      setState(() => _calendars = calendars);
      // One was joined in the settings: the months are read again.
      if (before != null && calendars?.length != before.length) {
        _phone.revision.value++;
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '쓰는 캘린더 잇기',
    children: [
      SettingsGroup(
        children: [
          for (final app in CalendarApp.on(
            defaultTargetPlatform,
            isGalaxy: widget.isGalaxy,
          ))
            _row(app),
        ],
      ),
      const SizedBox(height: 8),
    ],
  );

  Widget _row(CalendarApp app) {
    final steps = CalendarAppGuide.steps(
      app,
      systemVersion: widget.systemVersion,
    );
    final isThere = _calendars?.any(app.holds) ?? false;
    // What these two hold is on the phone whatever account it is kept in.
    final isOwn = app == CalendarApp.apple || app == CalendarApp.samsung;
    final isReady = isThere || isOwn && _calendars != null;
    final isOpened = _opened == app;
    final canOpen = !isReady && !isOwn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: canOpen ? isOpened : null,
          child: SettingsTile(
            icon: Icons.calendar_month_rounded,
            iconColor: app.color,
            title: app.label,
            subtitle: isReady ? '적은 일정이 듀잇에도 보여요' : null,
            trailing: isReady
                ? Icon(
                    Icons.check_circle_rounded,
                    size: 24,
                    color: context.colors.accent,
                  )
                : canOpen
                ? AnimatedRotation(
                    turns: isOpened ? .5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 24,
                      color: context.colors.disabled,
                    ),
                  )
                : null,
            onTap: canOpen
                ? () => setState(() => _opened = isOpened ? null : app)
                : null,
          ),
        ),
        AppAnimatedSize(
          child: canOpen && isOpened
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: _way(app, steps),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _way(CalendarApp app, List<String> steps) {
    if (steps.isEmpty) {
      return const _Aside(
        '안드로이드에서는 네이버 캘린더에만 적은 일정을 아직 가져오지 못해요. '
        '구글 캘린더에 적은 일정은 보여요.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NumberedStep(
              number: index + 1,
              text: AppUtils.keepWords(step),
            ),
          ),
        if (app == CalendarApp.naver) ...[
          const _Server(),
          const SizedBox(height: 10),
          const _Aside('로그인이 안 되면 네이버 보안설정의 2단계 인증에서 ‘애플리케이션 비밀번호’를 만들어 적어요.'),
          const SizedBox(height: 16),
        ],
        AppNormalButton(text: '설정 열기', onTap: _phone.openAccounts),
      ],
    );
  }
}

/// The address to type in the settings, which nobody should have to.
class _Server extends StatelessWidget {
  const _Server();

  Future<void> _copy() async {
    await Clipboard.setData(
      const ClipboardData(text: CalendarAppGuide.naverServer),
    );
    AppUtils.showSnackBar('서버 주소를 복사했어요');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              CalendarAppGuide.naverServer,
              style: TextStyle(
                color: colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          TextButton(
            onPressed: _copy,
            style: TextButton.styleFrom(minimumSize: const Size(56, 48)),
            child: const Text('복사'),
          ),
        ],
      ),
    );
  }
}

class _Aside extends StatelessWidget {
  const _Aside(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.55),
  );
}
