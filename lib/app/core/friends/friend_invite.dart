import 'package:duty_it/app/core/utils/app_link.dart';

/// An invitation to be friends as it goes from one phone to another in a
/// message, and how the app of the other one finds it again.
abstract final class FriendInvite {
  /// What to send while the website has no page for a link. Whoever gets it puts
  /// the whole message into the app.
  static String messageFor(String token, {required String line}) =>
      '$line\n\n'
      '듀잇 앱의 함께 > 친구 추가 > 코드 입력에 이 메시지를 붙여 넣으면 친구가 돼요. '
      '7일 동안 쓸 수 있어요.\n\n'
      '초대 코드: $token';

  /// Up to the dot or the bracket that ends the sentence it stands in.
  static final _address = RegExp(
    r'https?://[A-Za-z0-9._~:/?#@&=%+-]*[A-Za-z0-9/_-]',
  );

  /// As the server makes them: too long to be anything somebody would write.
  static final _token = RegExp(
    r'(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{20,64}(?![A-Za-z0-9_-])',
  );

  /// The invitation somewhere in [text], with whatever else was copied along.
  /// Null where there is none.
  static AppLink? findIn(String text) {
    for (final address in _address.allMatches(text)) {
      final uri = Uri.tryParse(address[0]!);
      final link = uri == null ? null : AppLink.fromUri(uri);
      if (link is InviteLink || link is RoomLink) return link;
    }
    final token = _token.firstMatch(text.replaceAll(_address, ' '))?[0];
    return token == null ? null : InviteLink(token);
  }
}
