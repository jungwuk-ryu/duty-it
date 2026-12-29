import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What a push that came while the app is open is about.
enum InAppPushKind { event, job, volunteer, friends, wake, general }

/// A push to show inside the app, and what tapping it opens.
class InAppPush {
  const InAppPush({
    required this.title,
    required this.body,
    required this.kind,
    required this.onOpen,
  });

  final String title;
  final String body;
  final InAppPushKind kind;
  final VoidCallback onOpen;
}

/// A push that came while the app is open, dropped in from the top as the
/// system shows one: tapping it opens what it is about, and it goes away by
/// itself, on a swipe up, or when the next one comes.
class InAppPushBanner extends StatefulWidget {
  const InAppPushBanner({
    super.key,
    required this.push,
    required this.onClosed,
    this.visibleFor = defaultVisibleFor,
  });

  static const defaultVisibleFor = Duration(seconds: 5);

  final InAppPush push;
  final VoidCallback onClosed;
  final Duration visibleFor;

  static OverlayEntry? _entry;

  /// Shows [push] over every screen, in place of one already showing.
  static void show(InAppPush push, {OverlayState? overlay}) {
    final host = overlay ?? Get.key.currentState?.overlay;
    if (host == null) return;
    _removeCurrent();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => InAppPushBanner(
        push: push,
        onClosed: () {
          if (identical(_entry, entry)) _entry = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _entry = entry;
    host.insert(entry);
  }

  static void _removeCurrent() {
    final entry = _entry;
    _entry = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  @override
  State<InAppPushBanner> createState() => _InAppPushBannerState();
}

class _InAppPushBannerState extends State<InAppPushBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<Offset> _slide =
      Tween(begin: const Offset(0, -1.15), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _motion,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        ),
      );
  Timer? _timer;
  bool _started = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    unawaited(HapticFeedback.lightImpact());
    _timer = Timer(widget.visibleFor, _close);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _motion.value = 1;
    } else {
      unawaited(_motion.forward());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (mounted && !MediaQuery.of(context).disableAnimations) {
      await _motion.reverse();
    }
    widget.onClosed();
  }

  void _open() {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    widget.onClosed();
    widget.push.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _motion.drive(CurveTween(curve: Curves.easeOut)),
                child: Dismissible(
                  key: const ValueKey('in-app-push'),
                  direction: DismissDirection.up,
                  onDismissed: (_) {
                    _closing = true;
                    _timer?.cancel();
                    widget.onClosed();
                  },
                  child: _BannerCard(push: widget.push, onTap: _open),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.push, required this.onTap});

  final InAppPush push;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(22);
    return Semantics(
      container: true,
      liveRegion: true,
      button: true,
      label: [
        '새 알림',
        push.title,
        push.body,
      ].where((s) => s.isNotEmpty).join(', '),
      hint: '눌러서 열기, 위로 밀어서 닫기',
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .5 : .14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: dark ? colors.mutedSurface : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: colors.border.withValues(alpha: .7)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  _KindTile(push.kind),
                  const SizedBox(width: 12),
                  Expanded(child: _BannerText(push)),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colors.muted,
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

class _KindTile extends StatelessWidget {
  const _KindTile(this.kind);

  final InAppPushKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget icon(IconData icon) => Icon(icon, size: 21, color: colors.accent);
    Widget asset(String path) =>
        AppAssetIcon(asset: path, width: 21, height: 21, color: colors.accent);
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: colors.accentSurface,
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: switch (kind) {
        InAppPushKind.event => asset(Assets.icons.calendar.path),
        InAppPushKind.job => asset(Assets.icons.job.path),
        InAppPushKind.volunteer => icon(Icons.volunteer_activism_outlined),
        InAppPushKind.friends => icon(Icons.group_outlined),
        InAppPushKind.wake => icon(Icons.alarm_rounded),
        InAppPushKind.general => asset(Assets.icons.bell.path),
      },
    );
  }
}

class _BannerText extends StatelessWidget {
  const _BannerText(this.push);

  final InAppPush push;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '듀잇 · 지금',
          style: TextStyle(
            color: colors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
        if (push.title.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            push.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ],
        if (push.body.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            push.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}
