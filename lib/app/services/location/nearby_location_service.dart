import 'dart:async';

import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';

/// Why the phone's place could not be used.
enum NearbyLocateFailure {
  /// Location services are off for the whole phone.
  serviceOff,

  /// The person turned down the app's access just now.
  denied,

  /// Access is off and only the system settings can turn it on.
  deniedForever,

  /// The phone is outside Korea, where the server cannot measure distance.
  outsideKorea,

  /// The phone could not find its place in time.
  unavailable,
}

/// What asking for the phone's place came to.
sealed class NearbyLocateResult {
  const NearbyLocateResult();
}

class NearbyLocated extends NearbyLocateResult {
  const NearbyLocated(this.origin);
  final NearbyOrigin origin;
}

class NearbyNotLocated extends NearbyLocateResult {
  const NearbyNotLocated(this.reason);
  final NearbyLocateFailure reason;
}

/// The phone's location, behind a seam tests replace.
abstract interface class NearbyLocationSource {
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position?> lastKnownPosition();
  Future<Position> currentPosition({required Duration timeLimit});
  Future<bool> isApproximate();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class GeolocatorNearbySource implements NearbyLocationSource {
  const GeolocatorNearbySource();

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  @override
  Future<Position?> lastKnownPosition() => Geolocator.getLastKnownPosition();

  // The server works to 100 m, so a fix to about that is quicker and enough.
  @override
  Future<Position> currentPosition({required Duration timeLimit}) =>
      Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: timeLimit,
        ),
      );

  @override
  Future<bool> isApproximate() async =>
      await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// Finds the phone's place for nearby postings, once the person has agreed
/// to its use under the location-based service terms.
///
/// Nothing about the place is stored: each search asks the phone again and
/// keeps the answer only in memory.
class NearbyLocationService extends GetxService {
  NearbyLocationService({
    NearbyLocationSource source = const GeolocatorNearbySource(),
    AppSetting<String>? consent,
    DateTime Function()? now,
  }) : _phone = source,
       _givenConsent = consent,
       _now = now ?? DateTime.now;

  /// Bumped when the terms change enough to ask again.
  static const int termsVersion = 1;

  /// The location-based service terms the person agrees to.
  static const String termsUrl = 'https://www.dutyit.net/location-terms';

  /// A place this recent is still where the person is.
  static const Duration freshFor = Duration(minutes: 2);

  /// A place this old still beats none when the phone is slow to answer.
  static const Duration usableFor = Duration(minutes: 30);

  static const Duration _timeLimit = Duration(seconds: 10);

  final NearbyLocationSource _phone;
  final AppSetting<String>? _givenConsent;
  final DateTime Function() _now;

  AppSetting<String> get _consent =>
      _givenConsent ?? Get.find<AppSettingsService>().locationConsent;

  int _consentRevision = 0;

  bool get hasConsent => consentedAt != null;

  /// When the person agreed to the current terms.
  DateTime? get consentedAt {
    if (isClosed) return null;
    const prefix = 'v$termsVersion ';
    final saved = _consent.value;
    if (!saved.startsWith(prefix)) return null;
    final stamp = saved.substring(prefix.length);
    final time = DateTime.tryParse(stamp);
    // Accept only the format we wrote. tryParse alone normalizes invalid
    // dates, and a truncated record must not grant permission.
    return time?.toIso8601String() == stamp ? time : null;
  }

  void giveConsent() {
    if (isClosed) return;
    _consentRevision++;
    _consent.value = 'v$termsVersion ${_now().toIso8601String()}';
  }

  void withdrawConsent() {
    if (isClosed) return;
    _consentRevision++;
    _consent.value = '';
  }

  /// Asks the phone where it is, asking for access first if it has not been
  /// asked yet. Call only once the person has agreed.
  Future<NearbyLocateResult> locate() async {
    final revision = _consentRevision;
    bool allowed() => revision == _consentRevision && hasConsent;
    const unavailable = NearbyNotLocated(NearbyLocateFailure.unavailable);
    try {
      if (!allowed()) return unavailable;
      if (!await _phone.isServiceEnabled().timeout(_timeLimit)) {
        return const NearbyNotLocated(NearbyLocateFailure.serviceOff);
      }
      if (!allowed()) return unavailable;
      var permission = await _phone.checkPermission().timeout(_timeLimit);
      if (!allowed()) return unavailable;
      final asked = permission == LocationPermission.denied;
      if (asked) permission = await _phone.requestPermission();
      if (!allowed()) return unavailable;
      switch (permission) {
        case LocationPermission.denied:
          return const NearbyNotLocated(NearbyLocateFailure.denied);
        // iOS counts a refusal just given as for good; the person only now
        // said no, so it is not yet for the settings to undo.
        case LocationPermission.deniedForever when asked:
          return const NearbyNotLocated(NearbyLocateFailure.denied);
        case LocationPermission.deniedForever:
          return const NearbyNotLocated(NearbyLocateFailure.deniedForever);
        case LocationPermission.unableToDetermine:
          return const NearbyNotLocated(NearbyLocateFailure.unavailable);
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }

      final position = await _position(allowed);
      if (position == null || !allowed()) return unavailable;
      if (!NearbyOrigin.isInKorea(position.latitude, position.longitude)) {
        return const NearbyNotLocated(NearbyLocateFailure.outsideKorea);
      }
      final approximate = await _isApproximate();
      if (!allowed()) return unavailable;
      return NearbyLocated(
        NearbyOrigin(
          latitude: position.latitude,
          longitude: position.longitude,
          approximate: approximate,
          foundAt: _now(),
        ),
      );
    } catch (e) {
      // The place itself never goes into a report.
      if (kDebugMode) debugPrint('Nearby location failed: ${e.runtimeType}');
      return unavailable;
    }
  }

  /// Whether the place can be had now without asking the person anything:
  /// location is on, and the app may use it.
  Future<bool> canLocateWithoutAsking() async {
    try {
      if (!hasConsent || !await _phone.isServiceEnabled().timeout(_timeLimit)) {
        return false;
      }
      if (!hasConsent) return false;
      final permission = await _phone.checkPermission().timeout(_timeLimit);
      return hasConsent &&
          switch (permission) {
            LocationPermission.whileInUse || LocationPermission.always => true,
            _ => false,
          };
    } catch (_) {
      return false;
    }
  }

  Future<Position?> _position(bool Function() allowed) async {
    final last = await _lastKnown();
    if (!allowed()) return null;
    if (last != null && _recent(last, freshFor)) return last;
    try {
      return await _phone
          .currentPosition(timeLimit: _timeLimit)
          .timeout(_timeLimit);
    } on TimeoutException {
      return last != null && _recent(last, usableFor) ? last : null;
    }
  }

  Future<Position?> _lastKnown() async {
    try {
      return await _phone.lastKnownPosition().timeout(_timeLimit);
    } catch (_) {
      return null;
    }
  }

  bool _recent(Position position, Duration limit) {
    final age = _now().difference(position.timestamp);
    return !age.isNegative && age <= limit;
  }

  Future<bool> _isApproximate() async {
    try {
      return await _phone.isApproximate().timeout(_timeLimit);
    } catch (_) {
      return false;
    }
  }

  Future<bool> openAppSettings() => _phone.openAppSettings();

  Future<bool> openLocationSettings() => _phone.openLocationSettings();
}
