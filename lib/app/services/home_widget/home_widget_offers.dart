import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';

/// Which widgets the app has offered to add, and to whom: each account is
/// offered each widget once, and no one is offered two things in a day.
class HomeWidgetOffers {
  HomeWidgetOffers({required this.box, required this._now});

  static const _lastShownKey = 'introducedAt';
  static const _guest = 'guest';

  final LocalBox box;
  final DateTime Function() _now;

  static String _offeredKey(HomeWidgetKind kind, String? uid) =>
      'offered:${kind.code}:${uid ?? _guest}';
  static String _hadBookmarksKey(String uid) => 'hadBookmarks:$uid';

  bool wasOffered(HomeWidgetKind kind, String? uid) =>
      box.hasData(_offeredKey(kind, uid)) ||
      // Declined before signing in: the same person, most likely.
      box.hasData(_offeredKey(kind, null));

  // Keep the in-memory flag for this session even if there is no room to
  // remember the introduction across launches.
  Future<void> _remember(String key, Object value) =>
      box.write(key, value).catchError((_) {});

  Future<void> markOffered(HomeWidgetKind kind, String? uid) =>
      _remember(_offeredKey(kind, uid), true);

  /// Another introduction, such as the event alerts', was just shown.
  Future<void> markIntroduced() =>
      _remember(_lastShownKey, _now().toIso8601String());

  bool get introducedToday {
    final last = DateTime.tryParse(box.read<String>(_lastShownKey) ?? '');
    final now = _now();
    return last != null &&
        last.year == now.year &&
        last.month == now.month &&
        last.day == now.day;
  }

  /// Notes whether [uid] had bookmarks when the widgets first came: they are
  /// told about them on the bookmark tab, rather than after their next one.
  Future<void> noteFirstBookmarks(String uid, {required bool any}) async {
    final key = _hadBookmarksKey(uid);
    if (!box.hasData(key)) await _remember(key, any);
  }

  bool hadBookmarks(String uid) =>
      box.read<bool>(_hadBookmarksKey(uid)) ?? false;
}
