import 'dart:convert';
import 'dart:typed_data';

import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_envelope.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/merged_page.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_ledger.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:flutter/foundation.dart';

/// Days on which two phones wrote, and what came of it.
typedef DiaryMeeting = ({
  /// Lines of the one stand below those of the other now.
  Set<DiaryDay> joined,

  /// There are two photos, of which the person chooses one.
  Set<DiaryDay> photos,
});

/// Brings the pages on this phone and those in the account together.
///
/// The server cannot read them, so it neither merges nor chooses: where this
/// phone has not seen what the account has, it gets that first, puts the two
/// together, and sends them again. How this goes is laid down in the server's
/// `rules/duty-space.md`.
class DiaryEngine {
  DiaryEngine({
    required this._book,
    required this._ledger,
    required this._cipher,
    required this._account,
    required this._appVersion,
    this._mostPages = 100,
  });

  final DiaryBook _book;
  final DiaryLedger _ledger;
  final DiaryCipher _cipher;
  final DiaryAccount _account;
  final String _appVersion;

  /// How many pages go at once.
  final int _mostPages;

  /// And how much they weigh together, before they are written as text.
  static const _mostBytes = 2 * 1024 * 1024;
  static const _mostPerPage = 64 * 1024;

  /// The pages the account does not take, by how often they were edited then.
  /// They go again once somebody writes on, or the app starts anew.
  final _refused = <DiaryDay, ({int edits, String message})>{};

  /// The photos that were sent once more, after the account had them no longer.
  final _sentAgain = <String>{};

  /// The photos that need not be looked for any more: they are here, or the
  /// account does not have them.
  final _lookedFor = <String>{};
  bool _isStopped = false;

  /// Leaves everything as it is from here on.
  void stop() => _isStopped = true;

  /// Why the page of a day stays on this phone; null for one that goes.
  String? refusalOf(DiaryDay at) => switch (_refused[at]) {
    final refusal? when refusal.edits == _ledger.markOf(at).edits =>
      refusal.message,
    _ => null,
  };

  bool isUnreadable(DiaryDay at) =>
      _ledger.unreadable.contains(_cipher.idOf(at));

  /// The days whose page is not in the account the way it is here.
  Iterable<DiaryDay> get unsent =>
      {..._book.pages.value.keys, ..._ledger.marked}
          .where((at) => _ledger.markOf(at).edits > 0 && !_ledger.isApart(at))
          .where((at) => !isUnreadable(at) && refusalOf(at) == null);

  /// Sends and takes until both sides are even. Returns null when they are.
  Future<DiaryTrouble?> run({
    void Function(DiaryMeeting met)? onMeeting,
  }) async {
    if (_ledger.unreadable.isNotEmpty && _ledger.triedBy != _appVersion) {
      _ledger.startOver();
    }
    for (var round = 0; round < 200; round++) {
      if (_ledger.waiting.isEmpty) {
        if (await _makeReady() case final trouble?) return trouble;
        if (_isStopped) return DiaryTrouble.signedOut;
      }
      final (value: answer, :trouble) = await _account.sync({
        'vaultId': _cipher.vaultId,
        'cursor': _ledger.cursor,
        'changes': [for (final page in _ledger.waiting) page.toChange()],
        'more': unsent.length > _ledger.waiting.length,
      });
      if (_isStopped) return DiaryTrouble.signedOut;
      if (answer == null) {
        // Not even another day would it be taken like this.
        if (trouble == DiaryTrouble.refused) _ledger.waiting = const [];
        return trouble;
      }
      if (!_apply(answer, onMeeting)) return _fetchPhotos();
    }
    // Two phones that keep writing are caught up with by the next run.
    return null;
  }

  // ---------- Sending ----------

  void _refuse(DiaryDay at, String message, {int? edits}) => _refused[at] = (
    edits: edits ?? _ledger.markOf(at).edits,
    message: message,
  );

  /// Locks the next pages, once the photos on them are there.
  Future<DiaryTrouble?> _makeReady() async {
    for (final at in unsent.take(_mostPages).toList()) {
      if (_book.find(at)?.photo case final hash?) {
        final trouble = await _sendPhoto(at, hash);
        if (_isStopped || trouble != null) return trouble;
      }
    }
    final ready = <SentPage>[];
    var size = 0;
    for (final at in unsent.toList()) {
      if (ready.length == _mostPages || size > _mostBytes) break;
      final page = _book.find(at);
      final photo = switch (page?.photo) {
        final hash? => _ledger.photoOf(hash),
        null => null,
      };
      // Somebody put it there only now. The next round takes it along.
      if (page?.photo != null && !(photo?.isSent ?? false)) continue;
      final body = page == null ? null : _cipher.lockPage(page);
      if (body != null && body.length > _mostPerPage) {
        _refuse(at, '글이 너무 길어요. 조금 줄여 주세요.');
        continue;
      }
      size += body?.length ?? 0;
      final (:version, :edits) = _ledger.markOf(at);
      ready.add(
        SentPage(
          at: at,
          id: _cipher.idOf(at),
          baseVersion: version,
          body: body == null ? null : base64Encode(body),
          photoHash: photo?.envelope,
          edits: edits,
        ),
      );
    }
    // Kept until there is an answer, whatever happens to the app until then.
    if (ready.isNotEmpty) _ledger.waiting = ready;
    return null;
  }

  Future<DiaryTrouble?> _sendPhoto(DiaryDay at, String hash) async {
    final known = _ledger.photoOf(hash);
    if (known?.isSent ?? false) return null;
    final Uint8List? file;
    try {
      file = await _book.photos.read(hash);
    } catch (error, stack) {
      await reportError('Diary photo unread (${error.runtimeType})', stack);
      _refuse(at, '사진을 읽지 못했어요.');
      return null;
    }
    if (_isStopped) return null;
    if (file == null) {
      if (known != null && !_sentAgain.contains(hash)) {
        // It never came here. The account may have it still.
        _ledger.notePhoto(hash, _with(known, isSent: true));
      } else if (_book.find(at)?.photo == hash) {
        // Nobody has it any more. What was written goes without.
        _book.edit(at, {DiaryPage.photoField: null});
      }
      return null;
    }
    // The same nonce as before makes the same envelope of it, so that it is
    // not there twice.
    final nonce = switch (known?.nonce) {
      final text? => base64Decode(text),
      null => _cipher.newPhotoNonce(),
    };
    final envelope = await _cipher.lockPhoto(file, nonce: nonce);
    if (_isStopped) return null;
    final photo = (
      envelope: DiaryPhotos.hashOf(envelope),
      nonce: base64Encode(nonce),
      isSent: false,
    );
    _ledger.notePhoto(hash, photo);
    switch (await _account.sendPhoto(photo.envelope, envelope)) {
      case null:
        if (!_isStopped) {
          _ledger.notePhoto(hash, _with(photo, isSent: true));
        }
        return null;
      case DiaryTrouble.refused || DiaryTrouble.notOffered:
        _refuse(at, '사진을 더 보관할 수 없어요.');
        return null;
      case final trouble:
        return trouble;
    }
  }

  static LockedPhoto _with(LockedPhoto photo, {required bool isSent}) =>
      (envelope: photo.envelope, nonce: photo.nonce, isSent: isSent);

  // ---------- Taking in ----------

  static List<Map<String, dynamic>> _items(Object? list) =>
      list is List ? [...list.whereType<Map<String, dynamic>>()] : const [];

  /// Takes in what the account says. Returns whether there is more to do.
  ///
  /// It all happens in one turn, which the box saves as one.
  bool _apply(
    Map<String, dynamic> answer,
    void Function(DiaryMeeting met)? onMeeting,
  ) {
    if (answer['reset'] == true && _ledger.cursor != null) {
      // The server came back from a backup, and counts anew: the same version
      // may be another text now. So nothing else in there is of use.
      _ledger.startOver();
      return true;
    }
    final cursor = answer['cursor'] as String;
    final sent = {for (final page in _ledger.waiting) page.id: page};
    for (final item in _items(answer['saved'])) {
      if (item case {'id': final String id, 'version': final int version}) {
        if (sent.remove(id) case final page?) {
          _ledger.noteSaved(page, version: version);
        }
      }
    }
    for (final item in _items(answer['rejected'])) {
      if (sent.remove(item['id']) case final page?) {
        _noteRejected(page, item['message']);
      }
    }
    final changes = <DiaryDay, DiaryPage?>{};
    final otherPhotos = <DiaryDay, String>{};
    final joined = <DiaryDay>{};
    for (final item in [
      ..._items(answer['conflicts']),
      ..._items(answer['entries']),
    ]) {
      sent.remove(item['id']);
      if (_receive(item) case (final at, final merged)) {
        changes[at] = merged.page;
        if (merged.isJoined) joined.add(at);
        if (merged.otherPhoto case final photo?) otherPhotos[at] = photo;
      }
    }
    // Every page that goes gets an answer. One without would go for ever.
    for (final page in sent.values) {
      _refuse(page.at, '저장하지 못했어요.', edits: page.edits);
    }
    _book.receive(changes, otherPhotos: otherPhotos);
    _ledger.noteRead(cursor);
    if (joined.isNotEmpty || otherPhotos.isNotEmpty) {
      onMeeting?.call((joined: joined, photos: {...otherPhotos.keys}));
    }
    return answer['more'] == true || unsent.isNotEmpty;
  }

  void _noteRejected(SentPage sent, Object? message) {
    final at = sent.at;
    final photo = _book.find(at)?.photo;
    if (_book.find(at) == null && _ledger.markOf(at).version == 0) {
      // It never got there, and is gone here too.
      _ledger.unmark(at);
    } else if ((photo, photo == null ? null : _ledger.photoOf(photo))
        case (final hash?, final known?) when _sentAgain.add(hash)) {
      // The account drops photos that were on no page for a while.
      _ledger.notePhoto(hash, _with(known, isSent: false));
    } else {
      _refuse(
        at,
        message is String ? message : '저장하지 못했어요.',
        edits: sent.edits,
      );
    }
  }

  /// Puts what the account has for a day together with what is here. Null where
  /// that changes nothing.
  (DiaryDay, MergedPage)? _receive(Map<String, dynamic> item) {
    final id = item['id'] as String;
    final version = item['version'] as int;
    final DiaryDay at;
    final DiaryPage? theirs;
    if (item['body'] case final String body) {
      final page = _open(id, body);
      if (page == null) {
        // Its version is not noted either: with that, an edit made here would
        // wipe out what nobody here has seen.
        _ledger.noteUnreadable(id, appVersion: _appVersion);
        return null;
      }
      theirs = page;
      at = page.at;
    } else {
      // Which day it was, only a phone that had the page can tell.
      final day = {
        ..._book.pages.value.keys,
        ..._ledger.marked,
      }.where((at) => _cipher.idOf(at) == id).firstOrNull;
      if (day == null) return null;
      theirs = null;
      at = day;
    }
    final mark = _ledger.markOf(at);
    if (mark.version == version) return null;
    // The page that is here belongs to somebody else. This one comes once that
    // is gone, unless they are the same.
    if (_ledger.isApart(at) && _book.find(at) != theirs) return null;

    if ((theirs?.photo, item['photoHash']) case (
      final hash?,
      final String envelope,
    )) {
      final known = _ledger.photoOf(hash);
      _ledger.notePhoto(hash, (
        envelope: envelope,
        nonce: known?.envelope == envelope ? known?.nonce : null,
        isSent: true,
      ));
    }
    final merged = MergedPage.of(
      theirs: theirs,
      mine: mark.edits > 0 ? _book.find(at) : null,
    );
    _ledger.noteReceived(at, version: version, differs: merged.page != theirs);
    return (at, merged);
  }

  DiaryPage? _open(String id, String body) {
    try {
      return _cipher.openPage(id, base64Decode(body));
    } on FormatException {
      return null;
    }
  }

  /// Brings the photos that are on pages from other phones, the last days
  /// first.
  Future<DiaryTrouble?> _fetchPhotos() async {
    final pages = [..._book.pages.value.values]
      ..sort((a, b) => b.day.compareTo(a.day));
    for (final page in pages) {
      final hash = page.photo;
      final known = hash == null ? null : _ledger.photoOf(hash);
      if (hash == null || known == null || _lookedFor.contains(hash)) continue;
      final isHere = await _book.photos.has(hash);
      if (_isStopped) return DiaryTrouble.signedOut;
      if (!isHere) {
        final (value: envelope, :trouble) = await _account.fetchPhoto(
          known.envelope,
        );
        if (_isStopped) return DiaryTrouble.signedOut;
        switch (trouble) {
          // Gone for good. The page stays as it is: another phone may have it.
          case null || DiaryTrouble.notOffered || DiaryTrouble.refused:
            break;
          default:
            return trouble;
        }
        if (envelope != null && !await _keepPhoto(hash, envelope)) {
          return DiaryTrouble.full;
        }
        if (_isStopped) return DiaryTrouble.signedOut;
      }
      _lookedFor.add(hash);
    }
    return null;
  }

  /// Returns false where the phone has no room for it.
  Future<bool> _keepPhoto(String hash, Uint8List envelope) async {
    final file = await _cipher.openPhoto(envelope);
    // Nobody can put one photo in the place of another: the page says which.
    if (file == null || DiaryPhotos.hashOf(file) != hash || _isStopped) {
      return true;
    }
    try {
      await _book.photos.bring(hash, file);
    } catch (error, stack) {
      await reportError('Diary photo not kept (${error.runtimeType})', stack);
      return false;
    }
    if (_isStopped) return true;
    final nonce = DiaryEnvelope.nonceOf(envelope);
    _ledger.notePhoto(hash, (
      envelope: DiaryPhotos.hashOf(envelope),
      nonce: nonce == null ? null : base64Encode(nonce),
      isSent: true,
    ));
    return true;
  }
}
