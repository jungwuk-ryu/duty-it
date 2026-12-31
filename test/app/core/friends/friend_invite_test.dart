import 'package:duty_it/app/core/friends/friend_invite.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:flutter_test/flutter_test.dart';

const _token = 'aB3_xY-9kLmN0pQrStUvWz';

void main() {
  String? invited(String text) => switch (FriendInvite.findIn(text)) {
    InviteLink(:final token) => token,
    _ => null,
  };

  test('is found in the message it came with', () {
    final message = FriendInvite.messageFor(_token, line: '나님이 근무를 같이 보자고 해요');
    expect(invited(message), _token);
    // As a chat hands it on, and with what was typed around it.
    expect(invited('[김하린] [오후 3:42] $message\n이거 넣어 봐!'), _token);
    expect(invited('  $_token\n'), _token);
    expect(invited('초대 코드:$_token.'), _token);
  });

  test('is found in an address, whatever follows it', () {
    for (final text in [
      'https://www.dutyit.net/f/$_token',
      '근무 같이 봐요\nhttps://www.dutyit.net/f/$_token',
      '(https://www.dutyit.net/f/$_token).',
      'https://www.dutyit.net/f/$_token에서 봐요',
    ]) {
      expect(invited(text), _token, reason: text);
    }
    expect(
      FriendInvite.findIn('https://www.dutyit.net/r/$_token'),
      isA<RoomLink>().having((it) => it.token, 'token', _token),
    );
  });

  test('is not made up from anything else', () {
    for (final text in [
      '',
      '4803',
      '코드는 4803이야',
      '010-1234-5678',
      '내일 근무 바꿀 사람 있나요',
      'https://example.com/f/$_token',
      'https://www.dutyit.net/w/$_token',
      '${_token * 4} 너무 길어요',
    ]) {
      expect(FriendInvite.findIn(text), isNull, reason: text);
    }
  });
}
