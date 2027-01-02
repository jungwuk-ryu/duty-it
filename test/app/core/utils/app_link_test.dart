import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads where an alarm leads', () {
    expect(AppLink.of('/friends/requests'), const FriendsLink());
    expect(AppLink.of('/friends'), const FriendsLink());
    expect(AppLink.of('/friends/12'), const FriendPageLink(12));
    expect(AppLink.of('/friends/blocked'), const BlockedPeopleLink());
    expect(
      AppLink.of('/meetups/2026-12-30', type: 'MEETUP_INVITED'),
      MeetupLink(DateTime.utc(2026, 12, 30)),
    );
    // Pushes write their kind in small letters.
    for (final type in ['MEETUP_ANSWERED', 'meetup_answered']) {
      expect(
        AppLink.of('/meetups/2026-12-30', type: type),
        MeetupLink(DateTime.utc(2026, 12, 30), isMine: true),
      );
    }
  });

  test('knows the ward and its months', () {
    expect(AppLink.of('/ward', type: 'WARD_JOINED'), const WardLink());
    expect(AppLink.of('/ward?me=12'), const WardLink(me: 12));
    expect(
      AppLink.of('/ward/rosters/2027-01?me=12'),
      WardLink(me: 12, month: DateTime.utc(2027)),
    );
    // Which one it is does not keep it from leading to the ward.
    for (final odd in ['me=', 'me=0', 'me=x', 'you=3', 'me=%FF', 'me=%']) {
      expect(AppLink.of('/ward?$odd'), const WardLink(), reason: odd);
    }
    expect(
      AppLink.of('/ward/rosters/2027-01'),
      WardLink(month: DateTime.utc(2027)),
    );
    expect(const WardLink().isOfFriends, isTrue);
    expect(const WardInviteLink('abcdefgh').isOfFriends, isFalse);
  });

  test('knows an application by its posting', () {
    expect(
      AppLink.of('/job-applications/77', type: 'job_interview'),
      const CandidacyLink(77),
    );
    expect(const CandidacyLink(77).isOfFriends, isFalse);
  });

  test('knows the alarms of the phone', () {
    final link = AppLink.of('/wake/alarms', type: 'wake_alarm_unconfirmed');
    expect(link, const WakeAlarmsLink());
    expect(link!.isOfFriends, isFalse);
  });

  test('knows who wakes whom', () {
    for (final (path, link) in [
      ('/wake/requests', const WakeRequestsLink()),
      ('/wake/helper', const WakeHelperLink()),
    ]) {
      expect(AppLink.of(path, type: 'wake_help_request'), link);
      expect(link.isOfFriends, isFalse);
    }
  });

  test('knows no page behind anything else', () {
    for (final path in [
      null,
      7,
      '',
      'friends/12',
      '/',
      '/friends/0',
      '/friends/-1',
      '/friends/0x1F',
      '/friends/12/13',
      '/friends/99999999999999999999',
      '/meetups',
      '/meetups/2026-11-31',
      '/meetups/2026-1-3',
      '/friends/%ff',
      '/ward/rosters',
      '/ward/rosters/2027-1',
      '/ward/rosters/2027-01/3',
      '/ward/members/7',
      '/job-applications',
      '/job-applications/0',
      '/job-applications/77/days',
      '/something/new',
      'https://www.dutyit.net/friends/12',
    ]) {
      expect(AppLink.of(path), isNull, reason: '$path');
    }
  });

  test('reads what a friend sent', () {
    AppLink? read(String url) => AppLink.fromUri(Uri.parse(url));
    const token = 'Zm9vYmFyYmF6cXV4MTIz_-';
    expect(read('https://www.dutyit.net/f/$token'), const InviteLink(token));
    expect(
      read('https://www.dutyit.net/f/$token/?utm_source=x#y'),
      const InviteLink(token),
    );
    expect(read('https://www.dutyit.net/r/$token'), const RoomLink(token));
    expect(
      read('https://www.dutyit.net/w/$token'),
      const WardInviteLink(token),
    );
    // From the page of the website, inside an app that keeps links to itself.
    expect(read('dutyit://f/$token'), const InviteLink(token));
    expect(read('dutyit://r/$token'), const RoomLink(token));
    expect(read('dutyit://w/$token/'), const WardInviteLink(token));
    for (final other in [
      'http://www.dutyit.net/f/$token',
      'https://dutyit.net.example.com/f/$token',
      'https://me@www.dutyit.net/f/$token',
      'https://www.dutyit.net:8080/f/$token',
      'https://www.dutyit.net/f/',
      'https://www.dutyit.net/f/a b',
      'https://www.dutyit.net/f/..%2F..%2Fadmin',
      'https://www.dutyit.net/f/%ff%fe',
      // These two are for a browser, with the app or without.
      'https://www.dutyit.net/o/$token',
      'https://www.dutyit.net/d/$token',
      'https://www.dutyit.net/events/7',
      'dutyit://o/$token',
      'dutyit://d/$token',
      'dutyit://f/',
      'dutyit://f/%ff%fe',
      'dutyit://me@f/$token',
      'dutyit://f:1/$token',
    ]) {
      expect(read(other), isNull, reason: other);
    }
  });
}
