import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// This phone, as the account's list of signed-in devices knows it.
@immutable
class LoginDevice {
  const LoginDevice({
    required this.key,
    required this.name,
    required this.platform,
    this.appVersion,
  });

  /// Made on this phone and kept on it alone. A backup put onto another phone
  /// must not carry it along, or the two would pass for one.
  final String key;
  final String name;
  final String platform;
  final String? appVersion;

  static const _channel = MethodChannel('com.dutyit.app/device');

  Map<String, dynamic> toJson() => {
    'key': key,
    'name': name,
    'platform': platform,
    'appVersion': ?appVersion,
  };

  /// Null where the phone cannot tell, as before it was first unlocked.
  static Future<LoginDevice?> read() async {
    if (kIsWeb) return null;
    try {
      final told = await _channel
          .invokeMapMethod<String, Object?>('describe')
          .timeout(const Duration(seconds: 3));
      if (told == null) return null;
      String? version;
      try {
        version = (await PackageInfo.fromPlatform()).version;
      } catch (_) {
        // The list goes without it.
      }
      return fromPhone(told, defaultTargetPlatform, appVersion: version);
    } on MissingPluginException {
      return null;
    } catch (error, stack) {
      await reportError('Device unknown (${error.runtimeType})', stack);
      return null;
    }
  }

  @visibleForTesting
  static LoginDevice? fromPhone(
    Map<String, Object?> told,
    TargetPlatform platform, {
    String? appVersion,
  }) {
    final key = told['key'];
    if (key is! String || !RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(key)) {
      return null;
    }
    final isTablet = told['isTablet'] == true;
    final name = told['name'];
    return switch (platform) {
      TargetPlatform.iOS => LoginDevice(
        key: key,
        name: isTablet ? 'iPad' : _iPhones[told['model']] ?? 'iPhone',
        platform: isTablet ? 'IPAD' : 'IPHONE',
        appVersion: appVersion,
      ),
      TargetPlatform.android => LoginDevice(
        key: key,
        name: name is String && name.trim().isNotEmpty ? name : 'Android',
        platform: isTablet ? 'ANDROID_TABLET' : 'ANDROID_PHONE',
        appVersion: appVersion,
      ),
      _ => null,
    };
  }

  /// iOS tells a model only by its number.
  static const _iPhones = {
    'iPhone8,1': 'iPhone 6s',
    'iPhone8,2': 'iPhone 6s Plus',
    'iPhone8,4': 'iPhone SE',
    'iPhone9,1': 'iPhone 7',
    'iPhone9,3': 'iPhone 7',
    'iPhone9,2': 'iPhone 7 Plus',
    'iPhone9,4': 'iPhone 7 Plus',
    'iPhone10,1': 'iPhone 8',
    'iPhone10,4': 'iPhone 8',
    'iPhone10,2': 'iPhone 8 Plus',
    'iPhone10,5': 'iPhone 8 Plus',
    'iPhone10,3': 'iPhone X',
    'iPhone10,6': 'iPhone X',
    'iPhone11,2': 'iPhone XS',
    'iPhone11,4': 'iPhone XS Max',
    'iPhone11,6': 'iPhone XS Max',
    'iPhone11,8': 'iPhone XR',
    'iPhone12,1': 'iPhone 11',
    'iPhone12,3': 'iPhone 11 Pro',
    'iPhone12,5': 'iPhone 11 Pro Max',
    'iPhone12,8': 'iPhone SE (2세대)',
    'iPhone13,1': 'iPhone 12 mini',
    'iPhone13,2': 'iPhone 12',
    'iPhone13,3': 'iPhone 12 Pro',
    'iPhone13,4': 'iPhone 12 Pro Max',
    'iPhone14,2': 'iPhone 13 Pro',
    'iPhone14,3': 'iPhone 13 Pro Max',
    'iPhone14,4': 'iPhone 13 mini',
    'iPhone14,5': 'iPhone 13',
    'iPhone14,6': 'iPhone SE (3세대)',
    'iPhone14,7': 'iPhone 14',
    'iPhone14,8': 'iPhone 14 Plus',
    'iPhone15,2': 'iPhone 14 Pro',
    'iPhone15,3': 'iPhone 14 Pro Max',
    'iPhone15,4': 'iPhone 15',
    'iPhone15,5': 'iPhone 15 Plus',
    'iPhone16,1': 'iPhone 15 Pro',
    'iPhone16,2': 'iPhone 15 Pro Max',
    'iPhone17,1': 'iPhone 16 Pro',
    'iPhone17,2': 'iPhone 16 Pro Max',
    'iPhone17,3': 'iPhone 16',
    'iPhone17,4': 'iPhone 16 Plus',
    'iPhone17,5': 'iPhone 16e',
    'iPhone18,1': 'iPhone 17 Pro',
    'iPhone18,2': 'iPhone 17 Pro Max',
    'iPhone18,3': 'iPhone 17',
    'iPhone18,4': 'iPhone Air',
    'iPhone18,5': 'iPhone 17e',
    'iPhone19,2': 'iPhone 18 Pro',
    'iPhone19,3': 'iPhone 18 Pro Max',
    'iPhone19,7': 'iPhone 18 Pro Max',
    'iPhone19,4': 'iPhone Duo',
  };
}
