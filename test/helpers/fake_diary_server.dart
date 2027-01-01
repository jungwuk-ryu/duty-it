import 'dart:convert';
import 'dart:typed_data';

typedef DiaryServerAnswer = (int status, Object? body);

/// The account's side of the locked diary, deciding as the server does: it
/// stores nothing over what a phone has not seen, and never knows what any of
/// it says.
class FakeDiaryServer {
  FakeDiaryServer({this.hashOf, this.pageSize = 100});

  /// What a photo has to go by. Whatever it does without.
  final String Function(Uint8List file)? hashOf;

  /// How many pages are given at once.
  final int pageSize;

  /// The diary that is turned on, as it was sent; null for none.
  Map<String, dynamic>? vault;
  int keyVersion = 1;

  /// Changes when the server came back from a backup.
  int epoch = 1;
  int _revision = 0;
  int? _lastSavedAt;
  Map<String, _Entry> _entries = {};
  Map<String, Uint8List> photos = {};
  int mostPhotos = 1000;

  /// Which diary was opened on which device.
  final opened = <int, String>{};

  /// Whether this server is from before there were locked diaries.
  bool isOld = false;

  String? get _vaultId => vault?['vaultId'] as String?;

  /// How many pages there are.
  int get count => _entries.values.where((it) => it.body != null).length;

  /// The locked pages, by their ids.
  Map<String, String> get bodies => {
    for (final MapEntry(key: id, value: entry) in _entries.entries)
      id: ?entry.body,
  };

  bool isOpenOn(int device) => vault != null && opened[device] == _vaultId;

  static DiaryServerAnswer _fail(int status, String code, [String? message]) =>
      (
        status,
        {
          'code': code,
          'message': message ?? code,
          'timestamp': '2026-12-28T08:00:00',
        },
      );

  static final _path = RegExp('^/v1/diary/(vault|sync|photos)(/.*)?\$');

  /// What [device] is told. [body] is what was sent, read from JSON; for a
  /// photo the bytes.
  DiaryServerAnswer answer(
    int device,
    String method,
    String path, {
    Map<String, String> query = const {},
    Object? body,
    int now = 0,
  }) {
    final match = _path.firstMatch(path);
    if (isOld || match == null) return _fail(404, 'NOT_FOUND');
    final rest = match[2] ?? '';
    return switch ((method, match[1], rest)) {
      ('GET', 'vault', '') =>
        vault == null ? _fail(404, 'NOT_FOUND') : (200, _told(device)),
      ('POST', 'vault', '') => _turnOn(device, body as Map<String, dynamic>),
      ('DELETE', 'vault', '') => _turnOff(query['vaultId']),
      ('PUT', 'vault', '/keys') => _changeKeys(
        device,
        body as Map<String, dynamic>,
      ),
      ('POST', 'vault', '/open') => _open(
        device,
        (body as Map<String, dynamic>)['vaultId'] as String,
      ),
      ('DELETE', 'vault', _) when rest.startsWith('/open/') => _lock(
        int.parse(rest.substring('/open/'.length)),
      ),
      ('POST', 'sync', '') => _sync(device, body as Map<String, dynamic>, now),
      ('PUT', 'photos', _) => _putPhoto(
        device,
        rest.substring(1),
        body as Uint8List,
      ),
      ('GET', 'photos', _) =>
        _refusal(device) ??
            switch (photos[rest.substring(1)]) {
              final file? => (200, file),
              null => _fail(404, 'NOT_FOUND', '사진을 찾을 수 없습니다'),
            },
      _ => _fail(405, 'METHOD_NOT_ALLOWED'),
    };
  }

  Map<String, dynamic> _told(int device) => {
    ...vault!,
    'keyVersion': keyVersion,
    'entryCount': count,
    'lastSavedAt': _lastSavedAt,
    'open': isOpenOn(device),
  };

  DiaryServerAnswer _turnOn(int device, Map<String, dynamic> sent) {
    if (vault == null) {
      vault = sent;
      keyVersion = 1;
      _entries = {};
      photos = {};
      _revision = 0;
      _lastSavedAt = null;
      epoch++;
    }
    if (_vaultId != sent['vaultId']) return _fail(409, 'DIARY_ALREADY_ON');
    opened[device] = _vaultId!;
    return (201, _told(device));
  }

  DiaryServerAnswer _turnOff(String? vaultId) {
    if (vault == null) return (204, null);
    if (_vaultId != vaultId) return _fail(409, 'DIARY_VAULT_CHANGED');
    vault = null;
    _entries = {};
    photos = {};
    return (204, null);
  }

  DiaryServerAnswer _changeKeys(int device, Map<String, dynamic> sent) {
    if (_refusal(device, sent['vaultId'] as String) case final refusal?) {
      return refusal;
    }
    final changes = {
      'passwordKey': ?sent['passwordKey'],
      'recoveryKey': ?sent['recoveryKey'],
    };
    if (changes.isEmpty) return _fail(400, 'INVALID_REQUEST');
    final isRepeated = changes.entries.every(
      (change) => jsonEncode(vault![change.key]) == jsonEncode(change.value),
    );
    if (!isRepeated) {
      if (sent['keyVersion'] != keyVersion) {
        return _fail(409, 'DIARY_KEYS_CHANGED');
      }
      vault = {...vault!, ...changes};
      keyVersion++;
    }
    return (200, _told(device));
  }

  DiaryServerAnswer _open(int device, String vaultId) {
    if (_vaultId != vaultId) return _fail(409, 'DIARY_VAULT_CHANGED');
    opened[device] = vaultId;
    return (204, null);
  }

  DiaryServerAnswer _lock(int device) {
    opened.remove(device);
    return (204, null);
  }

  /// What is said instead to a device that has not opened the diary.
  DiaryServerAnswer? _refusal(int device, [String? vaultId]) {
    final openedHere = opened[device];
    if (vault == null || _vaultId != (vaultId ?? openedHere ?? _vaultId)) {
      return _fail(409, 'DIARY_VAULT_CHANGED');
    }
    return _vaultId == openedHere ? null : _fail(409, 'DIARY_LOCKED');
  }

  DiaryServerAnswer _putPhoto(int device, String hash, Uint8List file) {
    if (file.length > 200 * 1024 + 29) {
      return _fail(400, 'INVALID_REQUEST', '사진은 200KB까지 올릴 수 있습니다');
    }
    if (!_isLocked(file)) {
      return _fail(400, 'INVALID_REQUEST', '앱에서 잠근 내용이 아닙니다');
    }
    if (hashOf != null && hashOf!(file) != hash) {
      return _fail(400, 'INVALID_REQUEST', '사진의 내용이 주소의 해시와 다릅니다');
    }
    if (_refusal(device) case final refusal?) return refusal;
    if (!photos.containsKey(hash) && photos.length >= mostPhotos) {
      return _fail(409, 'CONFLICT', '일지 사진은 $mostPhotos장까지 저장할 수 있습니다');
    }
    photos[hash] = file;
    return (204, null);
  }

  static bool _isLocked(Uint8List file) => file.length >= 29 && file.first == 1;

  // ---------- Pages ----------

  DiaryServerAnswer _sync(int device, Map<String, dynamic> request, int now) {
    if (_refusal(device, request['vaultId'] as String) case final refusal?) {
      return refusal;
    }
    final changes = (request['changes'] as List).cast<Map<String, dynamic>>();
    if (changes.length > 100) return _fail(400, 'INVALID_REQUEST');

    final parts = (request['cursor'] as String?)?.split('.');
    final seen = switch (parts) {
      [final at, final revision]
          when int.parse(at) == epoch && int.parse(revision) <= _revision =>
        int.parse(revision),
      _ => null,
    };
    final before = _revision;
    final saved = <Map<String, dynamic>>[];
    final conflicts = <Map<String, dynamic>>[];
    final rejected = <Map<String, dynamic>>[];
    for (final change in changes) {
      final id = change['id'] as String;
      final stored = _entries[id];
      final message = _problemOf(change, stored);
      final body = change['body'] as String?;
      final photo = body == null ? null : change['photoHash'] as String?;
      if (message != null) {
        rejected.add({'id': id, 'message': message});
      } else if (stored != null &&
          stored.body == body &&
          stored.photo == photo) {
        saved.add({'id': id, 'version': stored.version, 'savedAt': stored.at});
      } else if (stored != null &&
          (seen == null || change['baseVersion'] != stored.version)) {
        conflicts.add(stored.told(id));
      } else {
        final entry = _entries[id] = _Entry(
          body: body,
          photo: photo,
          version: (stored?.version ?? 0) + 1,
          revision: ++_revision,
          at: now,
        );
        _lastSavedAt = now;
        saved.add({'id': id, 'version': entry.version, 'savedAt': now});
      }
    }
    Map<String, dynamic> told({
      required String cursor,
      required bool more,
      List<Map<String, dynamic>> entries = const [],
    }) => {
      'cursor': cursor,
      'reset': seen == null,
      'more': more,
      'entries': entries,
      'saved': saved,
      'conflicts': conflicts,
      'rejected': rejected,
    };

    if (request['more'] == true && changes.isNotEmpty && (seen ?? 0) < before) {
      return (200, told(cursor: '$epoch.${seen ?? 0}', more: true));
    }
    final upTo = changes.isEmpty ? _revision : before;
    final changed = [
      for (final MapEntry(key: id, value: entry) in _entries.entries)
        if (entry.revision > (seen ?? 0) && entry.revision <= upTo) (id, entry),
    ]..sort((a, b) => a.$2.revision.compareTo(b.$2.revision));
    final page = changed.take(pageSize).toList();
    final more = changed.length > page.length;
    final answered = {
      for (final item in [...saved, ...conflicts]) item['id'],
    };
    return (
      200,
      told(
        cursor: '$epoch.${more ? page.last.$2.revision : _revision}',
        more: more,
        entries: [
          for (final (id, entry) in page)
            if (!answered.contains(id)) entry.told(id),
        ],
      ),
    );
  }

  /// Why a page cannot be taken; null for one that can.
  String? _problemOf(Map<String, dynamic> change, _Entry? stored) {
    final id = change['id'] as String;
    if (!RegExp(r'^[A-Za-z0-9_-]{16,43}$').hasMatch(id)) return '장의 ID 가 아닙니다';
    for (final name in const ['body', 'photoHash']) {
      if (!change.containsKey(name)) {
        return '$name 가 없습니다. 비우려면 null 을 보내 주세요';
      }
    }
    final body = change['body'] as String?;
    if (body == null) return null;
    final locked = base64Decode(body);
    if (locked.length > 64 * 1024) return '한 장은 64KB까지 쓸 수 있습니다';
    if (!_isLocked(locked)) return '앱에서 잠근 내용이 아닙니다';
    final photo = change['photoHash'] as String?;
    return photo != null &&
            photo != stored?.photo &&
            !photos.containsKey(photo) &&
            // Only what would be stored is looked at.
            (stored == null || change['baseVersion'] == stored.version)
        ? '사진이 없습니다. 사진을 먼저 올려 주세요'
        : null;
  }

  /// Everything as it is now, for [restore].
  void Function() backUp() {
    final (entries, photos, revision) = (
      {..._entries},
      {...this.photos},
      _revision,
    );
    return () {
      _entries = {...entries};
      this.photos = {...photos};
      _revision = revision;
      // As those who run the server do after that.
      epoch++;
    };
  }
}

class _Entry {
  const _Entry({
    required this.body,
    required this.photo,
    required this.version,
    required this.revision,
    required this.at,
  });

  final String? body;
  final String? photo;
  final int version;
  final int revision;
  final int at;

  Map<String, dynamic> told(String id) => {
    'id': id,
    'version': version,
    'body': body,
    'photoHash': photo,
    'savedAt': at,
  };
}
