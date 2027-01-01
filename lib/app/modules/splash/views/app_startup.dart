import 'dart:async';

import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/splash/views/splash_view.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:flutter/material.dart';

/// Only required plugins run behind this screen. A late answer from a
/// timed-out attempt must not start the app a second time.
class AppStartup extends StatefulWidget {
  const AppStartup({super.key, required this.prepare, required this.start});

  final Future<void> Function() prepare;
  final FutureOr<Widget> Function() start;

  @override
  State<AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<AppStartup> {
  late Future<Widget> _attempt = _launch();
  bool _running = false;
  bool _hasLogo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasLogo) return;
    _hasLogo = true;
    // The phone shows the logo until the first frame, which would blink
    // without it.
    final binding = WidgetsBinding.instance..deferFirstFrame();
    unawaited(
      precacheImage(
        SplashView.logo,
        context,
      ).whenComplete(binding.allowFirstFrame),
    );
  }

  Future<Widget> _launch() async {
    _running = true;
    try {
      await widget.prepare().timeout(const Duration(seconds: 15));
      return await widget.start();
    } catch (error, stack) {
      _running = false;
      unawaited(reportError(error, stack));
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
    future: _attempt,
    builder: (_, snapshot) {
      if (snapshot.data case final app?) return app;
      final failed = snapshot.connectionState == ConnectionState.done;
      return MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        debugShowCheckedModeBanner: false,
        home: failed
            ? Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      child: EmptyStateMessage(
                        icon: Icons.refresh_rounded,
                        title: '앱을 시작하지 못했어요',
                        message: '기기의 저장 공간과 앱 업데이트를 확인한 뒤 다시 시도해 주세요.',
                        actionLabel: '다시 시도',
                        onAction: () {
                          if (_running) return;
                          setState(() {
                            _attempt = _launch();
                          });
                        },
                      ),
                    ),
                  ),
                ),
              )
            : const SplashView(),
      );
    },
  );
}
