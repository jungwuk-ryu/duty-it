import 'package:duty_it/app/core/utils/map_search.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../../helpers/fake_url_launcher.dart';

const _address = '대구광역시 서구 국채보상로 170, 3층 듀잇병원 (평리동)';
const _street = '대구광역시 서구 국채보상로 170';

void main() {
  late FakeUrlLauncher phone;

  setUp(() => phone = FakeUrlLauncher.install());

  void on(TargetPlatform platform, Set<String> schemes) {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    phone.schemes = {'https', ...schemes};
  }

  test('an iPhone opens the first map app it has', () async {
    final apps = ['nmap', 'kakaomap', 'comgooglemaps'];
    for (var missing = 0; missing <= apps.length; missing++) {
      on(TargetPlatform.iOS, apps.skip(missing).toSet());
      await MapSearch.open(_address);
    }

    final opened = [for (final launch in phone.launches) launch.url];
    final street = Uri.encodeComponent(_street);
    expect(opened, [
      'nmap://search?query=$street&appname=com.dutyit.app',
      'kakaomap://search?q=$street',
      'comgooglemaps://?q=$street',
      // Apple Maps gets the hospital's name as well.
      'https://maps.apple.com/?q=${Uri.encodeComponent(_address)}',
    ]);
    expect(
      {for (final launch in phone.launches) launch.mode},
      {PreferredLaunchMode.externalApplication},
    );
  });

  test('an Android phone falls back to its own map app', () async {
    final apps = ['nmap', 'kakaomap', 'geo'];
    for (var missing = 0; missing < apps.length; missing++) {
      on(TargetPlatform.android, apps.skip(missing).toSet());
      await MapSearch.open(_address);
    }

    expect([
      for (final launch in phone.launches) Uri.parse(launch.url).scheme,
    ], apps);
    final geo = phone.launches.last.url;
    expect(geo, 'geo:0,0?q=${Uri.encodeComponent(_street)}');
    expect(geo, isNot(contains('+')));
  });

  test('a phone without a map app gets the map on the web', () async {
    on(TargetPlatform.android, {});

    await MapSearch.open(_address);

    final launch = phone.launches.single;
    expect(
      Uri.decodeFull(launch.url),
      'https://map.naver.com/p/search/$_street',
    );
    expect(launch.mode, PreferredLaunchMode.inAppBrowserView);
  });

  test('staying in the app does not bring up the next map', () async {
    on(TargetPlatform.iOS, {'nmap', 'kakaomap', 'comgooglemaps'});
    phone.opens = false;

    await MapSearch.open(_address);

    expect(phone.launches, hasLength(1));
  });

  test('the street address ends at the building number', () {
    for (final (address, street) in [
      (_address, _street),
      ('경기도 의정부시 송산로939번길 79 (산곡동)', '경기도 의정부시 송산로939번길 79'),
      ('강원특별자치도 평창군 진부면 오대산3길 58, 요양원', '강원특별자치도 평창군 진부면 오대산3길 58'),
      ('부산광역시 금정구 금단로 140-2, 요양병원', '부산광역시 금정구 금단로 140-2'),
      ('인천광역시 제물포구 인항로 27-0, 대학병원', '인천광역시 제물포구 인항로 27'),
      ('경상남도 양산시 대운1길 111 7-155, 요양원', '경상남도 양산시 대운1길 111'),
      ('세종특별자치시  연서면 효교로 135-16', '세종특별자치시 연서면 효교로 135-16'),
      // No street in these, so they stay whole.
      ('경기도 용인시 처인구 양지면 양지리 123-4', '경기도 용인시 처인구 양지면 양지리 123-4'),
      ('서울 종로구', '서울 종로구'),
      ('', ''),
    ]) {
      expect(MapSearch.streetAddress(address), street);
    }
  });
}
