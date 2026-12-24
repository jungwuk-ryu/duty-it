import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:flutter/foundation.dart';

/// An item an answer shows, as the server filled it in: an event, a job
/// posting, a company or a volunteer program.
class EntityItem {
  const EntityItem(this.ref, this.data);

  /// The item [ref] names in [document], if the server filled it in.
  static EntityItem? of(WidgetDocument document, Object? ref) {
    final key = asText(ref);
    final parsed = EntityRef.parse(key);
    if (parsed == null) return null;
    final data = document.entities[parsed.key];
    if (data == null) return null;
    return EntityItem(parsed, data);
  }

  final EntityRef ref;
  final Map<String, dynamic> data;

  String get kind => ref.kind;
  int get id => ref.id;

  String? _text(String key) {
    final value = asText(data[key])?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  String get title => switch (kind) {
    'company' => _text('name') ?? '병원',
    _ => _text('title') ?? '제목 없음',
  };

  /// As the answer was made.
  bool get bookmarkedThen => asBool(data['isBookmarked']) ?? false;

  String get kindLabel => switch (kind) {
    'event' => '행사',
    'job' => '채용',
    'company' => '병원',
    'volunteer' => '봉사',
    _ => '항목',
  };

  String? get imageUrl {
    final url = _text('imageUrl');
    return url != null && url.startsWith('https://') ? url : null;
  }

  /// Where it was first posted, or the company's homepage.
  String? get sourceUrl {
    final url = _text(kind == 'company' ? 'homepage' : 'sourceUrl');
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAuthority) return null;
    return uri.scheme == 'https' || uri.scheme == 'http' ? url : null;
  }

  String? get companyName => _text('companyName');

  /// A short line on what time it is about: a deadline, a state.
  ({String text, bool urgent})? get badge {
    switch (kind) {
      case 'job':
        if (asBool(data['isActive']) == false) {
          return (text: '마감', urgent: false);
        }
        final deadline = parseEventTimestamp(_text('deadline'));
        if (deadline != null) return _countdown(deadline, closed: '마감');
        final text = _text('deadlineText');
        if (text == null) return null;
        if (text.contains('상시')) return (text: '상시채용', urgent: false);
        if (text.contains('채용시')) return (text: '채용시 마감', urgent: false);
        return (
          text: text.length > 12 ? '${text.substring(0, 12)}…' : text,
          urgent: false,
        );
      case 'event':
        final recruitEnd = parseEventTimestamp(_text('recruitmentEndAt'));
        if (recruitEnd != null && kstDaysUntil(recruitEnd) >= 0) {
          final days = kstDaysUntil(recruitEnd);
          if (days <= 7) {
            return (text: days == 0 ? '오늘 신청 마감' : '신청 D-$days', urgent: true);
          }
        }
        final status = _text('statusLabel');
        return status == null ? null : (text: status, urgent: false);
      case 'volunteer':
        final recruitEnd = parseEventTimestamp(_text('recruitEndDate'));
        if (recruitEnd != null && kstDaysUntil(recruitEnd) >= 0) {
          final days = kstDaysUntil(recruitEnd);
          if (days <= 7) {
            return (text: days == 0 ? '오늘 모집 마감' : '모집 D-$days', urgent: true);
          }
        }
        final status = _text('statusLabel');
        return status == null ? null : (text: status, urgent: false);
      case 'company':
        final count = asInt(data['activeJobPostingCount']);
        if (count == null || count <= 0) return null;
        return (text: '모집 중 $count건', urgent: false);
    }
    return null;
  }

  static ({String text, bool urgent}) _countdown(
    DateTime when, {
    required String closed,
  }) {
    final days = kstDaysUntil(when);
    if (days < 0) return (text: closed, urgent: false);
    if (days == 0) return (text: 'D-Day', urgent: true);
    return (text: 'D-${days.toString().padLeft(2, '0')}', urgent: days <= 7);
  }

  /// Who posts it, and where.
  String? get byline {
    final parts = switch (kind) {
      'job' => [_text('companyName'), _short(_text('region'))],
      'event' => [_text('typeName'), _text('host')],
      'volunteer' => [
        _text('organizationName'),
        _short(_text('sigungu') ?? _text('region')),
      ],
      'company' => [_text('industry'), _short(_text('address'))],
      _ => const <String?>[],
    };
    final text = parts.whereType<String>().join(' · ');
    return text.isEmpty ? null : text;
  }

  /// The facts a row shows under the title.
  List<String> get facts {
    final list = switch (kind) {
      'job' => [_text('employmentType'), _text('career'), _text('salary')],
      'event' => [_period(_text('startAt'), _text('endAt'))],
      'volunteer' => [
        _text('categoryLabel'),
        _period(_text('activityStartDate'), _text('activityEndDate')),
        _text('place'),
      ],
      'company' => [
        _text('size'),
        switch (asInt(data['employees'])) {
          final count? when count > 0 => '직원 $count명',
          _ => null,
        },
      ],
      _ => const <String?>[],
    };
    return list.whereType<String>().toList();
  }

  /// The first two words of an address, as 서울 송파구.
  static String? _short(String? address) {
    if (address == null) return null;
    final words = address
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.length <= 2) return words.join(' ');
    return words.take(2).join(' ');
  }

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

  static String? _date(String? raw, {bool withTime = true}) {
    final instant = parseEventTimestamp(raw);
    if (instant == null) return null;
    final kst = instant.seoulWallTime;
    final day = '${kst.month}월 ${kst.day}일 (${_weekdays[kst.weekday - 1]})';
    final hasTime =
        raw!.contains(RegExp('[Tt ]')) && (kst.hour != 0 || kst.minute != 0);
    if (!withTime || !hasTime) return day;
    return '$day ${kst.hour.toString().padLeft(2, '0')}:${kst.minute.toString().padLeft(2, '0')}';
  }

  static String? _period(String? start, String? end) {
    final from = _date(start);
    if (from == null) return _date(end);
    final until = _date(end);
    if (until == null || until == from) return from;
    final startDay = parseEventTimestamp(start)!.seoulWallTime;
    final endDay = parseEventTimestamp(end)!.seoulWallTime;
    final sameDay =
        startDay.year == endDay.year &&
        startDay.month == endDay.month &&
        startDay.day == endDay.day;
    if (sameDay) {
      // The day is said once: only the time it ends at follows, if it has one.
      final day = _date(end, withTime: false)!;
      final time = until.substring(day.length).trim();
      return time.isEmpty ? from : '$from ~ $time';
    }
    return '$from ~ $until';
  }

  /// What a screen reader says for the row.
  String get spoken =>
      [kindLabel, title, ?byline, ?badge?.text, ...facts].join(', ');
}

/// What an answer calls the items its text names by their refs, such as
/// `volunteer:288`: the titles the server gave them for its widgets, or
/// else what kind of item each is.
class EntityNames implements RefNames {
  EntityNames(Map<String, Map<String, dynamic>> entities, {this.elsewhere})
    : _titles = {
        for (final MapEntry(:key, :value) in entities.entries)
          if (_titleOf(value) case final title?) key: title,
      };

  /// What the chat knows of an item no widget of this answer shows, as
  /// another answer showed it.
  final Map<String, dynamic>? Function(String ref)? elsewhere;
  final Map<String, String> _titles;

  /// What to call an item whose title the app was not given.
  static const _kinds = {
    'event': '행사',
    'job': '채용 공고',
    'company': '병원',
    'volunteer': '봉사 활동',
  };

  static String? _titleOf(Map<String, dynamic>? data) {
    if (data == null) return null;
    final title = asText(data['title'] ?? data['name'])?.trim();
    return title == null || title.isEmpty ? null : title;
  }

  @override
  String? nameOf(String ref) {
    final title = _titles[ref] ?? _titleOf(elsewhere?.call(ref));
    if (title != null) return title;
    // One of a kind from a newer server stays as written.
    return _kinds[EntityRef.parse(ref)?.kind];
  }

  @override
  bool operator ==(Object other) =>
      other is EntityNames &&
      other.elsewhere == elsewhere &&
      mapEquals(other._titles, _titles);

  @override
  int get hashCode => Object.hash(elsewhere, _titles.length);
}
