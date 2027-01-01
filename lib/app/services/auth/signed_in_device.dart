/// A device signed in to the account, as the server lists them.
class SignedInDevice {
  const SignedInDevice({
    required this.id,
    required this.name,
    required this.isTablet,
    required this.isCurrent,
    required this.openedAt,
    this.signedInAt,
    this.appVersion,
    this.hasDiaryOpen = false,
  });

  factory SignedInDevice.fromJson(Map<String, dynamic> json) => SignedInDevice(
    id: json['id'] as int,
    name: json['name'] as String,
    isTablet: const {'IPAD', 'ANDROID_TABLET'}.contains(json['platform']),
    isCurrent: json['current'] == true,
    openedAt: DateTime.parse('${json['openedAt']}Z'),
    signedInAt: switch (json['signedInAt']) {
      final String at => DateTime.tryParse('${at}Z'),
      _ => null,
    },
    appVersion: json['appVersion'] as String?,
    hasDiaryOpen: json['diaryOpen'] == true,
  );

  final int id;
  final String name;
  final bool isTablet;

  /// The one this app runs on.
  final bool isCurrent;

  /// When someone last opened the app there, on Korea's clocks.
  final DateTime openedAt;

  /// When someone signed in there, on Korea's clocks. The app signs in again by
  /// itself later on, which does not count.
  final DateTime? signedInAt;
  final String? appVersion;

  /// Whether the locked diary of the account can be read there.
  final bool hasDiaryOpen;
}
