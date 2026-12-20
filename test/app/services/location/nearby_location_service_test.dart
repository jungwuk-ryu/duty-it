import 'dart:async';

import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import '../../../helpers/fake_app_settings.dart';

final _now = DateTime(2026, 12, 20, 9);

Position _at(
  double latitude,
  double longitude, {
  Duration age = Duration.zero,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: _now.subtract(age),
  accuracy: 30,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class _Phone implements NearbyLocationSource {
  bool serviceOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission answer = LocationPermission.whileInUse;
  Position? last;
  Position? current;
  bool approximate = false;
  int requests = 0;
  int fixes = 0;

  @override
  Future<bool> isServiceEnabled() async => serviceOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return permission = answer;
  }

  @override
  Future<Position?> lastKnownPosition() async => last;

  @override
  Future<Position> currentPosition({required Duration timeLimit}) async {
    fixes++;
    return current ?? (throw TimeoutException('no fix', timeLimit));
  }

  @override
  Future<bool> isApproximate() async => approximate;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

void main() {
  late _Phone phone;
  late FakeSetting<String> consent;
  late NearbyLocationService service;

  setUp(() {
    phone = _Phone();
    consent = FakeSetting('');
    service = NearbyLocationService(
      source: phone,
      consent: consent,
      now: () => _now,
    )..giveConsent();
  });

  test('consent is kept with the terms version and can be withdrawn', () {
    expect(service.hasConsent, isTrue);
    expect(
      consent.value,
      startsWith('v${NearbyLocationService.termsVersion} '),
    );
    expect(service.consentedAt, _now);

    service.withdrawConsent();
    expect(service.hasConsent, isFalse);
    expect(service.consentedAt, isNull);

    // Agreeing to older terms is not agreeing to these.
    consent.value = 'v0 ${_now.toIso8601String()}';
    expect(service.hasConsent, isFalse);
  });

  test('the place goes to the server only to about 100 m', () async {
    phone.current = _at(37.566535, 126.977969);

    final result = await service.locate();

    final origin = (result as NearbyLocated).origin;
    expect(origin.toQuery(), {'latitude': '37.567', 'longitude': '126.978'});
    expect(origin.approximate, isFalse);
    expect(origin.foundAt, _now);
    expect(origin.toString(), isNot(contains('37')));
  });

  test('a place found a moment ago is used without a new fix', () async {
    phone.last = _at(35.1796, 129.0756, age: const Duration(minutes: 1));

    final result = await service.locate();

    expect((result as NearbyLocated).origin.latitude, 35.18);
    expect(phone.fixes, 0);
  });

  test('a slow phone falls back to a place from the last half hour', () async {
    phone.last = _at(35.1796, 129.0756, age: const Duration(minutes: 20));
    expect(await service.locate(), isA<NearbyLocated>());

    phone.last = _at(35.1796, 129.0756, age: const Duration(hours: 2));
    final stale = await service.locate();
    expect((stale as NearbyNotLocated).reason, NearbyLocateFailure.unavailable);
  });

  test('it asks for access once and says why it cannot go on', () async {
    phone.serviceOn = false;
    expect(
      (await service.locate() as NearbyNotLocated).reason,
      NearbyLocateFailure.serviceOff,
    );

    phone
      ..serviceOn = true
      ..permission = LocationPermission.denied
      ..answer = LocationPermission.deniedForever;
    // iOS reports a refusal given just now as for good.
    expect(
      (await service.locate() as NearbyNotLocated).reason,
      NearbyLocateFailure.denied,
    );
    expect(phone.requests, 1);

    // Asked again later, only the settings can turn it back on.
    expect(
      (await service.locate() as NearbyNotLocated).reason,
      NearbyLocateFailure.deniedForever,
    );
    expect(phone.requests, 1);
  });

  test('a phone outside Korea has nothing to measure from', () async {
    phone.current = _at(37.3349, -122.009);

    final result = await service.locate();

    expect(
      (result as NearbyNotLocated).reason,
      NearbyLocateFailure.outsideKorea,
    );
  });

  test('it tells, asking nothing, whether the place can be had', () async {
    expect(await service.canLocateWithoutAsking(), isTrue);

    phone.permission = LocationPermission.denied;
    expect(await service.canLocateWithoutAsking(), isFalse);

    phone
      ..permission = LocationPermission.always
      ..serviceOn = false;
    expect(await service.canLocateWithoutAsking(), isFalse);
    expect(phone.requests, 0);
  });

  test('an approximate place says so', () async {
    phone
      ..current = _at(33.4996, 126.5312)
      ..approximate = true;

    final origin = (await service.locate() as NearbyLocated).origin;

    expect(origin.approximate, isTrue);
    expect(NearbyOrigin.isInKorea(origin.latitude, origin.longitude), isTrue);
  });
}
