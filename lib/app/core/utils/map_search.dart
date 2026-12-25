import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows an address in a map app: Naver Map, KakaoMap, Google Maps, then the
/// phone's own, whichever comes first among those installed.
abstract final class MapSearch {
  static Future<void> open(String address) async {
    for (final app in _apps(address)) {
      try {
        if (!await canLaunchUrl(app)) continue;
        // iOS asks before it leaves for another app, and answers false for a
        // no. Going on to the next app would only ask again.
        await launchUrl(app, mode: LaunchMode.externalApplication);
        return;
      } catch (_) {
        // The next one may still open.
      }
    }

    try {
      final web = Uri.https(
        'map.naver.com',
        '/p/search/${streetAddress(address)}',
      );
      if (await launchUrl(web, mode: LaunchMode.inAppBrowserView)) return;
    } catch (_) {
      // Told below.
    }
    AppUtils.showSnackBar('지도에서 주소를 열지 못했어요.');
  }

  static List<Uri> _apps(String address) {
    if (kIsWeb) return const [];
    // Not queryParameters: map apps show the plus signs it has for spaces.
    final street = Uri.encodeComponent(streetAddress(address));
    final korean = [
      Uri.parse('nmap://search?query=$street&appname=com.dutyit.app'),
      Uri.parse('kakaomap://search?q=$street'),
    ];
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => [
        ...korean,
        Uri.parse('comgooglemaps://?q=$street'),
        // Apple Maps finds a hospital sooner by the name after its address.
        Uri.parse('https://maps.apple.com/?q=${Uri.encodeComponent(address)}'),
      ],
      // Google Maps answers geo: unless the phone has another app for it.
      TargetPlatform.android => [...korean, Uri.parse('geo:0,0?q=$street')],
      _ => const [],
    };
  }

  /// [address] up to its building number. Google Maps takes what follows, as
  /// in "동진로 22, 902호, 1101호", for places of their own.
  @visibleForTesting
  static String streetAddress(String address) =>
      _street.firstMatch(address)?[0]?.replaceAll(RegExp(r'\s+'), ' ') ??
      address;

  // "송산로939번길 79" goes on after its first number, and the "-0" some
  // addresses end in is no part of them.
  static final _street = RegExp(
    r'^.*?[가-힣\d](?:로|길)\s*\d+(?:-[1-9]\d*)?(?![\d가-힣])',
  );
}
