import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:flutter/foundation.dart';

/// From when on my duties are to be seen in the ward.
enum WardVisibility {
  joinedMonth('JOINED_MONTH', '들어온 달부터'),
  today('TODAY', '오늘부터'),
  all('ALL', '예전 것도');

  const WardVisibility(this.code, this.label);

  /// How the server writes it.
  final String code;
  final String label;

  static WardVisibility fromCode(Object? code) => values.firstWhere(
    (visibility) => visibility.code == code,
    orElse: () => joinedMonth,
  );
}

/// Somebody who came into the ward.
@immutable
class WardMember {
  const WardMember({
    required this.id,
    required this.name,
    this.isOwner = false,
    this.isUploader = false,
    this.friendId,
    this.friendRequestId,
  });

  factory WardMember.fromValue(Map<String, dynamic> value) => WardMember(
    id: value['memberId'] as int,
    name: value['name'] as String,
    isOwner: value['owner'] as bool,
    isUploader: value['uploader'] as bool,
    friendId: value['friendId'] as int?,
    friendRequestId: value['friendRequestId'] as int?,
  );

  final int id;

  /// As the roster has it.
  final String name;

  /// Looks after the ward: lets people in, and says who may upload rosters.
  final bool isOwner;

  /// The owner entrusted them with the rosters.
  final bool isUploader;

  /// Their number as a friend of mine, null while they are none.
  final int? friendId;

  /// My own request to be friends that they have not answered.
  final int? friendRequestId;

  WardMember copyWith({
    bool? isUploader,
    int? Function()? friendId,
    int? Function()? friendRequestId,
  }) => WardMember(
    id: id,
    name: name,
    isOwner: isOwner,
    isUploader: isUploader ?? this.isUploader,
    friendId: friendId == null ? this.friendId : friendId(),
    friendRequestId: friendRequestId == null
        ? this.friendRequestId
        : friendRequestId(),
  );

  Map<String, dynamic> toValue() => {
    'memberId': id,
    'name': name,
    'owner': isOwner,
    'uploader': isUploader,
    'friendId': friendId,
    'friendRequestId': friendRequestId,
  };
}

/// Myself in the ward.
@immutable
class WardMe {
  const WardMe({
    required this.id,
    required this.name,
    this.isOwner = false,
    this.canUpload = false,
    this.isInRoster = false,
    this.visibility = WardVisibility.joinedMonth,
    this.hearsOfRosters = true,
  });

  factory WardMe.fromValue(Map<String, dynamic> value) => WardMe(
    id: value['memberId'] as int,
    name: value['name'] as String,
    isOwner: value['owner'] as bool,
    canUpload: value['canUpload'] as bool,
    isInRoster: value['inRoster'] as bool,
    visibility: WardVisibility.fromCode(value['visibility']),
    hearsOfRosters: value['rosterAlarm'] as bool,
  );

  final int id;
  final String name;
  final bool isOwner;
  final bool canUpload;

  /// Whether the roster has my name. Without, no roster fills my calendar.
  final bool isInRoster;
  final WardVisibility visibility;

  /// Gets an alarm when somebody uploads one.
  final bool hearsOfRosters;

  WardMe copyWith({
    bool? canUpload,
    WardVisibility? visibility,
    bool? hearsOfRosters,
  }) => WardMe(
    id: id,
    name: name,
    isOwner: isOwner,
    canUpload: canUpload ?? this.canUpload,
    isInRoster: isInRoster,
    visibility: visibility ?? this.visibility,
    hearsOfRosters: hearsOfRosters ?? this.hearsOfRosters,
  );

  Map<String, dynamic> toValue() => {
    'memberId': id,
    'name': name,
    'owner': isOwner,
    'canUpload': canUpload,
    'inRoster': isInRoster,
    'visibility': visibility.code,
    'rosterAlarm': hearsOfRosters,
  };
}

/// Somebody who would like to come into the ward I look after.
@immutable
class WardJoinRequest {
  const WardJoinRequest({
    required this.id,
    required this.name,
    required this.isInRoster,
    required this.isInvited,
  });

  factory WardJoinRequest.fromValue(Map<String, dynamic> value) =>
      WardJoinRequest(
        id: value['id'] as int,
        name: value['name'] as String,
        isInRoster: value['inRoster'] as bool,
        isInvited: value['invited'] as bool,
      );

  final int id;
  final String name;

  /// The roster has this name, and nobody came in with it yet.
  final bool isInRoster;

  /// They had an invitation. Without, they looked the ward up by its name.
  final bool isInvited;
}

/// A ward I am in, as the server tells me of it.
@immutable
class Ward {
  const Ward({
    required this.hospital,
    required this.name,
    required this.me,
    this.asksFirst = true,
    this.isOpenToUploads = true,
    this.members = const [],
    this.waitingNames = const [],
    this.requests = const [],
    this.months = const [],
  });

  factory Ward.fromValue(Map<String, dynamic> value) => Ward(
    hospital: value['hospital'] as String,
    name: value['name'] as String,
    asksFirst: value['approvalRequired'] as bool,
    isOpenToUploads: value['openUpload'] as bool,
    me: WardMe.fromValue(value['me'] as Map<String, dynamic>),
    members: ServerValue.list(value['members'], WardMember.fromValue),
    waitingNames: [...(value['waitingNames'] as List).cast<String>()],
    requests: ServerValue.list(value['requests'], WardJoinRequest.fromValue),
    months: [
      for (final month in value['months'] as List) ServerValue.month(month),
    ],
  );

  final String hospital;
  final String name;

  /// Nobody comes in before the owner says yes.
  final bool asksFirst;

  /// Everybody may upload rosters, not just those the owner picked.
  final bool isOpenToUploads;
  final WardMe me;

  /// Everybody who came in, me included, in that order.
  final List<WardMember> members;

  /// Those in the last roster who did not come in yet. Nobody learns their
  /// names in full before they do.
  final List<String> waitingNames;

  /// Only the owner is told of them.
  final List<WardJoinRequest> requests;

  /// The months somebody uploaded a roster for.
  final List<DateTime> months;

  static const maxHospitalLength = 20;
  static const minNameLength = 2;
  static const maxNameLength = 12;
  static const maxPersonNameLength = 20;

  /// So many somebody can be in, those they asked to be let into among them.
  static const most = 5;

  WardMember? get owner => members.where((it) => it.isOwner).firstOrNull;

  Iterable<WardMember> get others => members.where((it) => it.id != me.id);

  WardMember? member(int? id) =>
      members.where((member) => member.id == id).firstOrNull;

  bool hasRosterOf(DateTime month) =>
      months.contains(DateTime.utc(month.year, month.month));

  Ward copyWith({
    bool? asksFirst,
    bool? isOpenToUploads,
    WardMe? me,
    List<WardMember>? members,
    List<WardJoinRequest>? requests,
    List<DateTime>? months,
  }) => Ward(
    hospital: hospital,
    name: name,
    asksFirst: asksFirst ?? this.asksFirst,
    isOpenToUploads: isOpenToUploads ?? this.isOpenToUploads,
    me: me ?? this.me,
    members: members ?? this.members,
    waitingNames: waitingNames,
    requests: requests ?? this.requests,
    months: months ?? this.months,
  );

  /// Changes what is said of the member [id].
  Ward withMember(int id, WardMember Function(WardMember member) change) =>
      copyWith(
        members: [
          for (final member in members)
            member.id == id ? change(member) : member,
        ],
      );

  /// For keeping on the phone. Requests are not: they may be answered from
  /// anywhere, and are of no use without the server.
  Map<String, dynamic> toValue() => {
    'hospital': hospital,
    'name': name,
    'approvalRequired': asksFirst,
    'openUpload': isOpenToUploads,
    'me': me.toValue(),
    'members': [for (final member in members) member.toValue()],
    'waitingNames': waitingNames,
    'requests': const <Object>[],
    'months': [for (final month in months) ServerValue.writeMonth(month)],
  };
}

/// A ward I asked to be let into.
@immutable
class WardApplication {
  const WardApplication({
    required this.id,
    required this.hospital,
    required this.name,
    this.ownerName,
    this.isDeclined = false,
  });

  factory WardApplication.fromValue(Map<String, dynamic> value) =>
      WardApplication(
        id: value['id'] as int,
        hospital: value['hospital'] as String,
        name: value['name'] as String,
        ownerName: value['ownerName'] as String?,
        isDeclined: value['declined'] as bool,
      );

  final int id;
  final String hospital;
  final String name;

  /// Who has to say yes. Only somebody who was invited learns that.
  final String? ownerName;
  final bool isDeclined;

  Map<String, dynamic> toValue() => {
    'id': id,
    'hospital': hospital,
    'name': name,
    'ownerName': ownerName,
    'declined': isDeclined,
  };
}

/// Where I stand with one ward: in it, waiting to be let in, or neither.
@immutable
class MyWard {
  const MyWard({this.ward, this.application});

  factory MyWard.fromValue(Map<String, dynamic> value) => MyWard(
    ward: switch (value['ward']) {
      final Map<String, dynamic> ward => Ward.fromValue(ward),
      _ => null,
    },
    application: switch (value['request']) {
      final Map<String, dynamic> request => WardApplication.fromValue(request),
      _ => null,
    },
  );

  final Ward? ward;
  final WardApplication? application;
}

/// Where I stand with all of them. Whoever looks after two, or helps out in
/// another, is in both.
@immutable
class MyWards {
  const MyWards({this.wards = const [], this.applications = const []});

  factory MyWards.fromValue(Map<String, dynamic> value) => MyWards(
    wards: ServerValue.list(value['wards'], Ward.fromValue),
    applications: ServerValue.list(
      value['requests'],
      WardApplication.fromValue,
    ),
  );

  /// In the order I came into them.
  final List<Ward> wards;
  final List<WardApplication> applications;
}

/// The way into my ward for those who work with me.
@immutable
class WardInvite {
  const WardInvite({
    required this.code,
    required this.url,
    required this.expiresAt,
  });

  factory WardInvite.fromValue(Map<String, dynamic> value) => WardInvite(
    code: value['code'] as String,
    url: value['url'] as String,
    expiresAt: ServerValue.time(value['expiresAt']),
  );

  /// Six letters and digits, none of which are mistaken for another.
  final String code;
  final String url;
  final DateTime expiresAt;

  static const codeLength = 6;

  static final _codeInText = RegExp(
    '(?<![A-Z0-9])[A-Z0-9]{3} ?[A-Z0-9]{3}(?![A-Z0-9])',
  );

  /// What of [text] can be a code. A whole message with one in it may have
  /// been pasted, in which it comes last.
  static String codeIn(String text) {
    final upper = text.toUpperCase();
    final letters = upper.replaceAll(RegExp('[^A-Z0-9]'), '');
    if (letters.length <= codeLength) return letters;
    final code = _codeInText.allMatches(upper).lastOrNull?.group(0);
    return code?.replaceAll(' ', '') ?? letters.substring(0, codeLength);
  }
}

/// What somebody who was invited sees of a ward before they come in.
@immutable
class WardPreview {
  const WardPreview({
    required this.token,
    required this.hospital,
    required this.name,
    required this.memberCount,
    required this.isMine,
  });

  factory WardPreview.fromValue(Map<String, dynamic> value) => WardPreview(
    token: value['token'] as String,
    hospital: value['hospital'] as String,
    name: value['name'] as String,
    memberCount: value['memberCount'] as int,
    isMine: value['joined'] as bool,
  );

  final String token;
  final String hospital;
  final String name;
  final int memberCount;

  /// I am in it already.
  final bool isMine;
}

/// What the rosters of a ward have under a name.
@immutable
class WardNameFound {
  const WardNameFound({
    required this.isFound,
    this.isTaken = false,
    this.months = const [],
  });

  factory WardNameFound.fromValue(Map<String, dynamic> value) => WardNameFound(
    isFound: value['found'] as bool,
    isTaken: value['taken'] as bool,
    months: ServerValue.list(
      value['months'],
      (month) => (
        month: ServerValue.month(month['month']),
        days: month['days'] as int,
      ),
    ),
  );

  final bool isFound;

  /// Somebody came in by that name before.
  final bool isTaken;

  /// How many days each roster would put into the calendar.
  final List<({DateTime month, int days})> months;

  int get days => months.fold(0, (sum, month) => sum + month.days);
}

/// Somebody in the roster of a ward.
@immutable
class WardPerson {
  const WardPerson({
    this.memberId,
    required this.name,
    required this.isInRoster,
    required this.roster,
    this.elsewhere = const {},
  });

  factory WardPerson.fromValue(Map<String, dynamic> value) => WardPerson(
    memberId: value['memberId'] as int?,
    name: value['name'] as String,
    isInRoster: value['inRoster'] as bool,
    roster: SharedRoster.fromValue({...value, 'sleeps': const []}),
    elsewhere: {
      // What an older version kept on the phone has none.
      for (final day in value['elsewhere'] as List? ?? const [])
        ServerValue.day(day),
    },
  );

  /// Null for somebody who did not come in yet: then the [name] has a letter
  /// missing.
  final int? memberId;
  final String name;
  final bool isInRoster;

  /// Their own calendar once they came in, or else what the roster says.
  final SharedRoster roster;

  /// The days they work on another ward they are in. Which one that is stays
  /// with them.
  final Set<DateTime> elsewhere;

  bool get hasJoined => memberId != null;

  Map<String, dynamic> toValue() => {
    'memberId': memberId,
    'name': name,
    'inRoster': isInRoster,
    'duties': roster.toValue()['duties'],
    'elsewhere': [for (final day in elsewhere) AppUtils.formatIsoDate(day)],
  };
}

/// A month of the ward.
@immutable
class WardRoster {
  const WardRoster({
    required this.month,
    this.uploadedAt,
    this.uploaderName,
    this.people = const [],
    this.differences = const {},
  });

  factory WardRoster.fromValue(Map<String, dynamic> value) => WardRoster(
    month: ServerValue.month(value['month']),
    uploadedAt: value['uploadedAt'] == null
        ? null
        : ServerValue.time(value['uploadedAt']),
    uploaderName: value['uploaderName'] as String?,
    people: ServerValue.list(value['people'], WardPerson.fromValue),
    differences: {
      for (final difference
          in (value['differences'] as List).cast<Map<String, dynamic>>())
        ServerValue.day(difference['date']): difference['typeId'] as String,
    },
  );

  final DateTime month;

  /// Null while nobody uploaded this month. What those who came in have in
  /// their calendars is there all the same.
  final DateTime? uploadedAt;

  /// Null once they left the ward.
  final String? uploaderName;

  /// Me first, then those who came in, then those who did not.
  final List<WardPerson> people;

  /// What the roster has on the days I changed in my calendar, by the types of
  /// duty I use myself.
  final Map<DateTime, String> differences;

  bool get isUploaded => uploadedAt != null;

  /// The same with the row of [me], a number as a member, as [mine] has it on
  /// the days it knows: the server may not have heard of them yet.
  WardRoster withMine(int me, SharedRoster mine) => WardRoster(
    month: month,
    uploadedAt: uploadedAt,
    uploaderName: uploaderName,
    people: [
      for (final person in people)
        if (person.memberId == me)
          WardPerson(
            memberId: me,
            name: person.name,
            isInRoster: person.isInRoster,
            roster: SharedRoster(days: {...person.roster.days, ...mine.days}),
            elsewhere: person.elsewhere,
          )
        else
          person,
    ],
    differences: differences,
  );

  Map<String, dynamic> toValue() => {
    'month': ServerValue.writeMonth(month),
    'uploadedAt': uploadedAt == null
        ? null
        : ServerValue.writeTime(uploadedAt!),
    'uploaderName': uploaderName,
    'people': [for (final person in people) person.toValue()],
    'differences': [
      for (final MapEntry(key: day, value: typeId) in differences.entries)
        {'date': AppUtils.formatIsoDate(day), 'typeId': typeId},
    ],
  };
}

/// A month as somebody read it off the roster of the ward, for everybody in
/// it.
@immutable
class WardSheet {
  const WardSheet({
    required this.month,
    required this.types,
    required this.rows,
  });

  final DateTime month;

  /// What the letters of [rows] stand for.
  final List<DutyType> types;

  /// Somebody a line, with the ids of their duties from the first day on. Null
  /// where the roster has none.
  final List<({String name, List<String?> duties})> rows;

  static const maxRows = 200;
  static const maxTypes = 60;

  /// What the ward has to know of a type of duty. What it pays and how its
  /// leaves are counted stays with the person.
  Map<String, dynamic> toValue() => {
    'types': [
      for (final type in types)
        {
          'id': type.id,
          'letter': type.letter,
          'name': type.name,
          'kind': type.kind.code,
          'startMinute': type.startMinute,
          'endMinute': type.endMinute,
          'leaveQuarters': type.leaveQuarters,
          'emergencyOff': type.emergencyOff,
        },
    ],
    'rows': [
      for (final row in rows) {'name': row.name, 'duties': row.duties},
    ],
  };
}
