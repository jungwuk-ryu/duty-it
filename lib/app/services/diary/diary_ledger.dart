import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';

/// How a page stands with the account: the version of it that was last gone on
/// from here, 0 for one never sent, and how often it was edited since. Without
/// edits there is nothing to send.
typedef DiaryMark = ({int version, int edits});

/// A photo as the account has it: by the hash of its [envelope]. The [nonce]
/// makes the same envelope of the same photo again; it is missing until the
/// photo itself was here.
typedef LockedPhoto = ({String envelope, String? nonce, bool isSent});

/// A page on its way. Until the account has answered it goes again exactly like
/// this: locked anew it would look like another one.
class SentPage {
  const SentPage({
    required this.at,
    required this.id,
    required this.baseVersion,
    required this.body,
    required this.photoHash,
    required this.edits,
  });

  /// Throws where another version of the app wrote it another way.
  factory SentPage.fromValue(Map<String, dynamic> value) => SentPage(
    at: _dayOf(value['at'] as String)!,
    id: value['id'] as String,
    baseVersion: value['baseVersion'] as int,
    body: value['body'] as String?,
    photoHash: value['photoHash'] as String?,
    edits: value['edits'] as int,
  );

  Map<String, dynamic> toValue() => {
    ...toChange(),
    'at': _nameOf(at),
    'edits': edits,
  };

  /// The way the account wants it. What is empty is said to be, or it would be
  /// taken for a mistake.
  Map<String, dynamic> toChange() => {
    'id': id,
    'baseVersion': baseVersion,
    'body': body,
    'photoHash': photoHash,
  };

  final DiaryDay at;
  final String id;
  final int baseVersion;

  /// Null for a page that was taken out.
  final String? body;
  final String? photoHash;

  /// The [DiaryMark.edits] it was sent with. More by the time of the answer
  /// means that somebody wrote on.
  final int edits;
}

String _nameOf(DiaryDay at) =>
    '${at.role.code}/${AppUtils.formatIsoDate(at.day)}';

DiaryDay? _dayOf(String name) {
  final [code, ...rest] = name.split('/');
  final role = DiaryRole.fromCode(code);
  final day = DateTime.tryParse('${rest.join('/')}T00:00:00Z');
  return role == null || day == null ? null : (role: role, day: day);
}

/// What this phone has to remember of the locked diary in the account, beside
/// the pages themselves.
///
/// Everything written in one turn is saved together. So a page and the version
/// it goes on from are never apart: a version without its text would have the
/// next edit wipe out what nobody here has seen.
class DiaryLedger {
  DiaryLedger(this._box);

  final LocalBox _box;

  static const _vaultKey = 'vault';
  static const _markPrefix = 'mark/';
  static const _photoPrefix = 'photo/';
  static const _writerPrefix = 'writer/';

  static const _unmarked = (version: 0, edits: 1);

  /// The writer of what several accounts had a part in.
  static const _several = '*';

  final _marks = <DiaryDay, DiaryMark>{};
  final _photos = <String, LockedPhoto>{};

  /// Who was signed in when the pages here were written, by the id in Firebase.
  final _writers = <DiaryDay, String>{};

  String? _vaultId;
  String? _owner;
  String? _cursor;
  int _count = 0;
  List<SentPage> _waiting = const [];
  Set<String> _unreadable = const {};
  String? _triedBy;
  bool _isJoined = false;

  /// Which diary it is about. Null while the account has none, as far as this
  /// phone knows.
  String? get vaultId => _vaultId;

  /// Whose account that is, by the id in Firebase.
  String? get owner => _owner;

  /// How many pages there are in the account, as it last said.
  int get count => _count;
  set count(int value) {
    if (value == _count) return;
    _count = value;
    _saveVault();
  }

  /// How far this phone has read; null for not at all.
  String? get cursor => _cursor;

  /// The pages sent last, until there is an answer.
  List<SentPage> get waiting => _waiting;
  set waiting(List<SentPage> value) {
    _waiting = value;
    _saveVault();
  }

  /// The pages that this version of the app cannot read, by their ids: a later
  /// one may have written them.
  Set<String> get unreadable => _unreadable;

  /// Which version of the app that was.
  String? get triedBy => _triedBy;

  /// Whether it was opened here, so that it is settled which of the pages that
  /// were here before go there.
  bool get isJoined => _isJoined;

  /// Reads what was saved, once the box is ready.
  void open() {
    for (final key in _box.keys) {
      if (key.startsWith(_markPrefix)) {
        final at = _dayOf(key.substring(_markPrefix.length));
        if ((at, _box.read<Object?>(key)) case (
          final at?,
          {'v': final int version, 'e': final int edits},
        )) {
          _marks[at] = (version: version, edits: edits);
        }
      } else if (key.startsWith(_writerPrefix)) {
        if ((
              _dayOf(key.substring(_writerPrefix.length)),
              _box.read<String>(key),
            )
            case (final at?, final writer?)) {
          _writers[at] = writer;
        }
      } else if (key.startsWith(_photoPrefix)) {
        if (_box.read<Object?>(key) case final Map<String, dynamic> value) {
          if (value['envelope'] case final String envelope) {
            _photos[key.substring(_photoPrefix.length)] = (
              envelope: envelope,
              nonce: value['nonce'] as String?,
              isSent: value['sent'] == true,
            );
          }
        }
      }
    }
    final value = _box.read<Map<String, dynamic>>(_vaultKey);
    if (value == null) return;
    _vaultId = value['id'] as String?;
    _owner = value['owner'] as String?;
    _count = value['count'] as int? ?? 0;
    _cursor = value['cursor'] as String?;
    _unreadable = {...?(value['unreadable'] as List?)?.cast<String>()};
    _triedBy = value['triedBy'] as String?;
    _isJoined = value['joined'] == true;
    try {
      _waiting = [
        for (final sent in value['waiting'] as List? ?? const [])
          SentPage.fromValue(sent as Map<String, dynamic>),
      ];
    } catch (_) {
      // They are still marked, and go once more: at worst a page meets itself.
    }
  }

  void _saveVault() => _write(
    _vaultKey,
    _vaultId == null
        ? null
        : {
            'id': _vaultId,
            'owner': _owner,
            'count': _count,
            'cursor': ?_cursor,
            if (_isJoined) 'joined': true,
            if (_waiting.isNotEmpty)
              'waiting': [for (final sent in _waiting) sent.toValue()],
            if (_unreadable.isNotEmpty) ...{
              'unreadable': [..._unreadable],
              'triedBy': ?_triedBy,
            },
          },
  );

  /// The box itself tells the person when the phone is full, and tries again.
  void _write(String key, Object? value) => unawaited(
    (value == null ? _box.remove(key) : _box.write(key, value)).catchError(
      (_) {},
    ),
  );

  // ---------- Pages ----------

  /// The days this phone has a mark for, those without a page included: they
  /// had one.
  Iterable<DiaryDay> get marked => _marks.keys;

  DiaryMark markOf(DiaryDay at) => _marks[at] ?? _unmarked;

  void _mark(DiaryDay at, DiaryMark? mark) {
    if (mark == null) {
      _marks.remove(at);
    } else {
      _marks[at] = mark;
    }
    _write(
      '$_markPrefix${_nameOf(at)}',
      mark == null ? null : {'v': mark.version, 'e': mark.edits},
    );
  }

  /// Somebody wrote on the page of a day, or took it out. One that never left
  /// this phone is gone without a trace then.
  void noteEdit(DiaryDay at, {required bool isThere}) {
    // The account may have one of that day too, which can come now.
    if (!isThere && isApart(at)) {
      _cursor = null;
      _saveVault();
    }
    final (:version, :edits) = markOf(at);
    final mayBeKnown = version > 0 || _waiting.any((sent) => sent.at == at);
    _mark(
      at,
      isThere || mayBeKnown ? (version: version, edits: edits + 1) : null,
    );
  }

  /// There is nothing more to remember of a day.
  void unmark(DiaryDay at) => _mark(at, null);

  /// The account has a page the way it was [sent].
  void noteSaved(SentPage sent, {required int version}) {
    final edits = markOf(sent.at).edits;
    _mark(sent.at, (version: version, edits: edits == sent.edits ? 0 : edits));
  }

  /// The page of a day goes on from [version] of the account now. It has to be
  /// sent where it [differs] from that.
  void noteReceived(
    DiaryDay at, {
    required int version,
    required bool differs,
  }) {
    _mark(at, (version: version, edits: differs ? markOf(at).edits + 1 : 0));
    _setWriter(at, _owner);
  }

  void noteUnreadable(String id, {required String appVersion}) {
    _unreadable = {..._unreadable, id};
    _triedBy = appVersion;
    _saveVault();
  }

  /// Everything up to [cursor] is here, and nothing is on its way.
  void noteRead(String cursor) {
    _cursor = cursor;
    _waiting = const [];
    _saveVault();
  }

  // ---------- Whose pages they are ----------

  void _setWriter(DiaryDay at, String? uid) {
    if (_writers[at] == uid) return;
    if (uid == null) {
      _writers.remove(at);
    } else {
      _writers[at] = uid;
    }
    _write('$_writerPrefix${_nameOf(at)}', uid);
  }

  /// Notes that [uid] is signed in, null for a guest, and what they have just
  /// [edited] of the days that have [pages]. What a guest wrote is of the first
  /// who signs in.
  void noteWriter(
    String? uid, {
    required Iterable<DiaryDay> pages,
    DiaryDay? edited,
  }) {
    final there = pages.toSet();
    for (final at in [..._writers.keys]) {
      if (!there.contains(at)) _setWriter(at, null);
    }
    if (uid == null) return;
    for (final at in there) {
      if (_writers[at] == null) _setWriter(at, uid);
    }
    if (edited != null && isAnothers(edited, uid)) _setWriter(edited, _several);
  }

  /// Whether the page of a day was written with another account than that of
  /// [uid], or with that as well.
  bool isAnothers(DiaryDay at, String uid) => switch (_writers[at]) {
    null => false,
    final writer => writer != uid,
  };

  Iterable<DiaryDay> pagesNotOf(String uid) =>
      _writers.keys.where((at) => isAnothers(at, uid));

  /// Whether the page of a day stays here, since it is not only of the account
  /// that this diary is in.
  bool isApart(DiaryDay at) => switch (_owner) {
    null => false,
    final owner => isAnothers(at, owner),
  };

  /// What was written with other accounts goes along from now on.
  void takeAlong() {
    if (_owner case final owner?) {
      for (final at in [...pagesNotOf(owner)]) {
        _setWriter(at, owner);
      }
    }
  }

  /// The diary is open here.
  void join() {
    if (_isJoined) return;
    _isJoined = true;
    _saveVault();
  }

  // ---------- Photos ----------

  /// How the account has the photo of [hash], which is that of its own file.
  LockedPhoto? photoOf(String hash) => _photos[hash];

  void notePhoto(String hash, LockedPhoto photo) {
    if (_photos[hash] == photo) return;
    _photos[hash] = photo;
    _write('$_photoPrefix$hash', {
      'envelope': photo.envelope,
      'nonce': ?photo.nonce,
      if (photo.isSent) 'sent': true,
    });
  }

  // ---------- All of it ----------

  /// Goes on with the diary [vaultId] in the account of [owner].
  void begin(String vaultId, {required String owner, required int count}) {
    forget();
    _vaultId = vaultId;
    _owner = owner;
    _count = count;
    _saveVault();
  }

  /// The account counts anew, or this version of the app can read more: every
  /// page goes there again as if for the first time.
  void startOver() {
    [..._marks.keys].forEach(unmark);
    for (final MapEntry(key: hash, value: photo) in [..._photos.entries]) {
      notePhoto(hash, (
        envelope: photo.envelope,
        nonce: photo.nonce,
        isSent: false,
      ));
    }
    _cursor = null;
    _waiting = const [];
    _unreadable = const {};
    _triedBy = null;
    _saveVault();
  }

  /// The account has no such diary any more. The pages stay on this phone.
  void forget() {
    startOver();
    for (final hash in [..._photos.keys]) {
      _photos.remove(hash);
      _write('$_photoPrefix$hash', null);
    }
    _vaultId = _owner = null;
    _count = 0;
    _isJoined = false;
    _saveVault();
  }
}
