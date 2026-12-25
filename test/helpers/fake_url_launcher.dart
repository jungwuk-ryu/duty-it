// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Stands in for the phone's other apps and records what was opened in them.
class FakeUrlLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  /// Takes over from the real one until the test ends.
  factory FakeUrlLauncher.install() {
    final previous = UrlLauncherPlatform.instance;
    final launcher = FakeUrlLauncher._();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    return launcher;
  }

  FakeUrlLauncher._();

  /// The schemes an app on this phone answers.
  Set<String> schemes = {'https'};

  /// Whether what is opened really opens.
  bool opens = true;

  /// Whether opening throws, as it does on an iPhone that is offline or an
  /// Android phone without a browser.
  bool throws = false;

  final launches = <({String url, PreferredLaunchMode mode})>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async =>
      schemes.contains(Uri.parse(url).scheme);

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url: url, mode: options.mode));
    if (throws) throw PlatformException(code: 'Error');
    return opens;
  }
}
