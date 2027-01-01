import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The devices signed in to the account, with a way to sign out one that is
/// lost or lent.
class SignedInDevices extends StatefulWidget {
  const SignedInDevices({super.key, this.clock = DateTime.now})
    : onLockDiary = null;

  /// Tells where the locked diary can be read instead, with a way to have one
  /// of them ask for the password again.
  const SignedInDevices.ofDiary({
    super.key,
    required Future<bool> Function(SignedInDevice device) this.onLockDiary,
  }) : clock = DateTime.now;

  final DateTime Function() clock;

  /// Locks the diary on a device, and tells whether it is.
  final Future<bool> Function(SignedInDevice device)? onLockDiary;

  @override
  State<SignedInDevices> createState() => _SignedInDevicesState();
}

class _SignedInDevicesState extends State<SignedInDevices> {
  final _api = Get.find<ApiClient>();
  List<SignedInDevice>? _devices;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    final result = await _api.getSignedInDevices();
    if (!mounted) return;
    setState(() {
      switch (result) {
        case RequestSuccess(:final data):
          // This one first, then the ones used last.
          _devices = [...data]
            ..sort(
              (a, b) => a.isCurrent == b.isCurrent
                  ? b.openedAt.compareTo(a.openedAt)
                  : a.isCurrent
                  ? -1
                  : 1,
            );
        case RequestFail():
          _failed = true;
      }
    });
  }

  void _signOut(SignedInDevice device) => unawaited(
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (dialog) => AccountDialog(
        title: '${device.name}에서 로그아웃할까요?',
        content: '그 기기에서는 다시 로그인해야 내 계정을 쓸 수 있어요.',
        actionText: '로그아웃',
        action: () async {
          final result = await _api.signOutDevice(device.id);
          if (result is RequestFail) {
            AppUtils.showSnackBar('로그아웃하지 못했어요. 다시 시도해 주세요');
            return false;
          }
          if (dialog.mounted) Navigator.of(dialog).pop();
          if (mounted) setState(() => _devices?.remove(device));
          AppUtils.showSnackBar('${device.name}에서 로그아웃했어요');
          return true;
        },
      ),
    ),
  );

  Future<void> _lockDiary(SignedInDevice device) async {
    if (await widget.onLockDiary!(device) && mounted) await _load();
  }

  static String _opened(DateTime openedAt, DateTime now) {
    final minutes = now.difference(openedAt).inMinutes;
    // The server notes an opening once in five minutes.
    if (minutes < 5) return '방금 열었어요';
    if (minutes < 60) return '$minutes분 전에 열었어요';
    final today = AppUtils.calendarDay(now);
    final day = switch (today
        .difference(AppUtils.calendarDay(openedAt))
        .inDays) {
      0 => '오늘',
      1 => '어제',
      _ => _date(openedAt, today),
    };
    return '$day ${DutyWords.clockOf(openedAt)}에 열었어요';
  }

  static String _date(DateTime at, DateTime today) => at.year == today.year
      ? '${at.month}월 ${at.day}일'
      : '${at.year}년 ${at.month}월 ${at.day}일';

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final now = widget.clock().toUtc().seoulWallTime;
    final isOfDiary = widget.onLockDiary != null;
    String use(SignedInDevice device) => switch (device) {
      SignedInDevice(isCurrent: true) when isOfDiary => '이 기기 · 일지가 열려 있어요',
      SignedInDevice(isCurrent: true) => '이 기기 · 지금 쓰고 있어요',
      SignedInDevice(:final hasDiaryOpen) when isOfDiary =>
        hasDiaryOpen ? '일지가 열려 있어요' : '비밀번호를 넣으면 열려요',
      SignedInDevice(:final openedAt) => _opened(openedAt, now),
    };
    String describe(SignedInDevice device) => [
      use(device),
      if (!isOfDiary)
        [
          if (device.signedInAt case final at?)
            '${_date(at, AppUtils.calendarDay(now))}에 로그인',
          if (device.appVersion case final version?) '버전 $version',
        ].join(' · '),
    ].where((line) => line.isNotEmpty).join('\n');
    Widget? action(SignedInDevice device) => switch (device) {
      SignedInDevice(isCurrent: true) => null,
      SignedInDevice(hasDiaryOpen: false) when isOfDiary => null,
      SignedInDevice(:final name) when isOfDiary => _DeviceButton(
        '잠그기',
        spoken: '$name의 일지 잠그기',
        onTap: () => unawaited(_lockDiary(device)),
      ),
      SignedInDevice(:final name) => _DeviceButton(
        '로그아웃',
        spoken: '$name에서 로그아웃',
        onTap: () => _signOut(device),
      ),
    };
    return AppAnimatedSize(
      child: SettingsGroup(
        title: '로그인한 기기',
        children: [
          if (devices == null)
            SettingsTile(
              icon: Icons.devices_rounded,
              title: '이 기기',
              subtitle: isOfDiary ? '일지가 열려 있어요' : '지금 쓰고 있어요',
            ),
          if (_failed)
            SettingsTile(
              icon: Icons.refresh_rounded,
              title: '다른 기기를 불러오지 못했어요',
              subtitle: '눌러서 다시 불러오기',
              onTap: () => unawaited(_load()),
            ),
          for (final device in devices ?? const <SignedInDevice>[])
            SettingsTile(
              icon: device.isTablet
                  ? Icons.tablet_rounded
                  : Icons.smartphone_rounded,
              title: device.name,
              subtitle: describe(device),
              trailing: action(device),
            ),
        ],
      ),
    );
  }
}

class _DeviceButton extends StatelessWidget {
  const _DeviceButton(this.label, {required this.spoken, required this.onTap});

  final String label;
  final String spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.secondaryText,
      minimumSize: const Size(48, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(label, semanticsLabel: spoken),
  );
}
