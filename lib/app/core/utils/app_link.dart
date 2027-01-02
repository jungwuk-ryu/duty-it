import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// A page of the app as the server writes it on an alarm, or a link people
/// send each other.
@immutable
sealed class AppLink {
  const AppLink();

  /// Whether it leads to friends or the ward, who may have changed with it.
  bool get isOfFriends => switch (this) {
    FriendsLink() ||
    FriendPageLink() ||
    BlockedPeopleLink() ||
    MeetupLink() ||
    WardLink() => true,
    InviteLink() ||
    RoomLink() ||
    WardInviteLink() ||
    CandidacyLink() ||
    WakeAlarmsLink() ||
    WakeRequestsLink() ||
    WakeHelperLink() => false,
  };

  /// Whether somebody sent it for me to come to them.
  bool get isInvitation =>
      this is InviteLink || this is RoomLink || this is WardInviteLink;

  static final _token = RegExp(r'^[A-Za-z0-9_-]{8,64}$');
  static final _number = RegExp(r'^[1-9]\d{0,17}$');
  static final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _month = RegExp(r'^\d{4}-\d{2}$');

  /// The page an alarm of [type] leads to, null for one this version has none
  /// for.
  static AppLink? of(Object? path, {Object? type}) {
    if (path is! String || !path.startsWith('/')) return null;
    final uri = Uri.tryParse(path);
    final segments = _segmentsOf(uri);
    return switch (segments) {
      ['friends'] || ['friends', 'requests'] => const FriendsLink(),
      ['friends', 'blocked'] => const BlockedPeopleLink(),
      ['friends', final id] when _number.hasMatch(id) => FriendPageLink(
        int.parse(id),
      ),
      ['meetups', final date] when _date.hasMatch(date) =>
        switch (AppUtils.parseIsoDate(date)) {
          final day? => MeetupLink(
            day,
            isMine: '$type'.toUpperCase() == 'MEETUP_ANSWERED',
          ),
          null => null,
        },
      ['ward'] => WardLink(me: _memberOf(uri)),
      ['ward', 'rosters', final month] when _month.hasMatch(month) => WardLink(
        me: _memberOf(uri),
        month: AppUtils.parseIsoDate('$month-01'),
      ),
      ['job-applications', final id] when _number.hasMatch(id) => CandidacyLink(
        int.parse(id),
      ),
      ['wake', 'alarms'] => const WakeAlarmsLink(),
      ['wake', 'requests'] => const WakeRequestsLink(),
      ['wake', 'helper'] => const WakeHelperLink(),
      _ => null,
    };
  }

  /// What a friend sent, as an address of the website, or as its page hands it
  /// on from within another app, where an iPhone does not open Duit by the
  /// address: `dutyit://f/{token}`.
  static AppLink? fromUri(Uri uri) {
    if (uri.userInfo.isNotEmpty) return null;
    final segments = switch (uri.scheme) {
      'https'
          when uri.host.toLowerCase() == 'www.dutyit.net' &&
              (!uri.hasPort || uri.port == 443) =>
        _segmentsOf(uri),
      'dutyit' when !uri.hasPort => [uri.host, ..._segmentsOf(uri)],
      _ => const <String>[],
    };
    return switch (segments) {
      ['f', final token] when _token.hasMatch(token) => InviteLink(token),
      ['r', final token] when _token.hasMatch(token) => RoomLink(token),
      ['w', final token] when _token.hasMatch(token) => WardInviteLink(token),
      _ => null,
    };
  }

  /// Which of my wards it is about, by the number I have in it.
  static int? _memberOf(Uri? uri) {
    try {
      final me = uri?.queryParameters['me'];
      return me != null && _number.hasMatch(me) ? int.parse(me) : null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  static List<String> _segmentsOf(Uri? uri) {
    try {
      return [...?uri?.pathSegments.where((segment) => segment.isNotEmpty)];
    } on FormatException {
      // Bytes that are no text.
      return const [];
    } on ArgumentError {
      return const [];
    }
  }
}

/// Friends, with what waits for an answer on top.
final class FriendsLink extends AppLink {
  const FriendsLink();
}

final class FriendPageLink extends AppLink {
  const FriendPageLink(this.id);

  final int id;

  @override
  bool operator ==(Object other) => other is FriendPageLink && other.id == id;

  @override
  int get hashCode => Object.hash(FriendPageLink, id);
}

final class BlockedPeopleLink extends AppLink {
  const BlockedPeopleLink();
}

/// A day I meet friends on, or was asked about.
final class MeetupLink extends AppLink {
  const MeetupLink(this.day, {this.isMine = false});

  final DateTime day;

  /// It is about what I asked, not what others asked me. Both may be there on
  /// one day.
  final bool isMine;

  @override
  bool operator ==(Object other) =>
      other is MeetupLink && other.day == day && other.isMine == isMine;

  @override
  int get hashCode => Object.hash(MeetupLink, day, isMine);
}

/// The ward in which I am the member [me], and its roster of a [month] by the
/// first day of it.
final class WardLink extends AppLink {
  const WardLink({this.me, this.month});

  /// Null from a server that knows of one ward only.
  final int? me;
  final DateTime? month;

  @override
  bool operator ==(Object other) =>
      other is WardLink && other.me == me && other.month == month;

  @override
  int get hashCode => Object.hash(WardLink, me, month);
}

/// A job I applied for, by its posting.
final class CandidacyLink extends AppLink {
  const CandidacyLink(this.posting);

  final int posting;

  @override
  bool operator ==(Object other) =>
      other is CandidacyLink && other.posting == posting;

  @override
  int get hashCode => Object.hash(CandidacyLink, posting);
}

/// Whether this phone is going to ring by the roster.
final class WakeAlarmsLink extends AppLink {
  const WakeAlarmsLink();
}

/// Those who asked me to call them when they do not get up.
final class WakeRequestsLink extends AppLink {
  const WakeRequestsLink();
}

/// Whom I asked the same of.
final class WakeHelperLink extends AppLink {
  const WakeHelperLink();
}

/// Somebody who wants to be friends, by the link or code they gave me.
final class InviteLink extends AppLink {
  const InviteLink(this.token);

  final String token;

  @override
  bool operator ==(Object other) => other is InviteLink && other.token == token;

  @override
  int get hashCode => Object.hash(InviteLink, token);
}

/// A room in which everybody becomes friends.
final class RoomLink extends AppLink {
  const RoomLink(this.token);

  final String token;

  @override
  bool operator ==(Object other) => other is RoomLink && other.token == token;

  @override
  int get hashCode => Object.hash(RoomLink, token);
}

/// A ward somebody would like me to come into.
final class WardInviteLink extends AppLink {
  const WardInviteLink(this.token);

  final String token;

  @override
  bool operator ==(Object other) =>
      other is WardInviteLink && other.token == token;

  @override
  int get hashCode => Object.hash(WardInviteLink, token);
}
