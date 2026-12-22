import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';

/// Short wording for the home-screen widgets, whose rows fit about nineteen
/// syllables. The widgets tidy what they load themselves by the same rules;
/// `test/fixtures/home_widgets.json` holds all three to them.
abstract final class WidgetText {
  static final _spaces = RegExp(r'\s+');
  static final _leadingMark = RegExp(r'^[\s★☆♥♡●○■□◆◇▶▷※*~!·•]+');
  static final _leadingBracket = RegExp(
    r'^(?:\[([^\[\]]*)\]|【([^【】]*)】)\s*(.*)$',
  );
  static final _leadingSeparator = RegExp(r'^[\s\-–—:·|,_]+');

  /// Labels that say only that this is a notice.
  static final _label = RegExp(
    r'^(?:\d{4}년?|신규|상시|긴급|급구|추가|재|직원|채용|모집|공고|대행|구인|안내|공지|알림)*$',
  );

  /// What is left of a title without its host still has to say something.
  static const _shortestTitle = 6;

  /// One line, without the marks and bracketed labels many titles start
  /// with. A bracket that only names the [owner] goes too; one that says
  /// something else loses just its brackets.
  static String cleanTitle(String title, String owner) {
    final line = _line(title);
    final name = _bare(owner);
    var clean = line.replaceFirst(_leadingMark, '');
    final kept = <String>[];
    while (true) {
      final match = _leadingBracket.firstMatch(clean);
      if (match == null) break;
      final text = (match.group(1) ?? match.group(2)!).trim();
      final bare = _bare(text);
      final namesOwner = bare.isNotEmpty && name.contains(bare);
      if (!namesOwner && !_label.hasMatch(bare)) kept.add(text);
      clean = match.group(3)!.replaceFirst(_leadingMark, '');
    }
    final result = [...kept, clean].where((part) => part.isNotEmpty).join(' ');
    return result.isEmpty ? line : result;
  }

  /// An event's title without the host's name leading it.
  static String eventTitle(String title, String host) {
    final clean = cleanTitle(title, host);
    final name = _line(host);
    if (name.isEmpty || !clean.startsWith(name)) return clean;
    final rest = clean
        .substring(name.length)
        .replaceFirst(_leadingSeparator, '');
    return rest.length < _shortestTitle ? clean : rest;
  }

  static final _trailingLegalForm = RegExp(r'\s*(?:\((?:주|유|재|사|의|학)\)|㈜)$');
  static final _namedInBrackets = RegExp(r'\(([^()]*(?:병\s?원|의원|요양원))\)$');
  static final _foundation = RegExp(r'^.*?재단\s*(?=.*(?:병원|의원|요양원))');

  /// A workplace's own name: without its legal form, or the foundation that
  /// runs it.
  static String organization(String name) {
    final line = _line(name).replaceAll('（', '(').replaceAll('）', ')');
    final plain = CompanyText.plainName(line)
        .replaceFirst(_trailingLegalForm, '');
    final inner = _namedInBrackets.firstMatch(plain)?.group(1)?.trim();
    if (inner != null) return inner;
    return plain.replaceFirst(_foundation, '');
  }

  static final _workplace = RegExp(
    r'([가-힣A-Za-z0-9]+?)(?:요양병원|병원|의원|의료원|의료센터|요양원|요양센터|보건소)',
  );
  static final _genericName = RegExp(
    r'^(?:상급|종합|대학|요양|재활|한방|치과|정신|전문|노인|일반|지역|중소|대형|급성기|우리|저희|당|본|간호사|간호)*(?:[가-힣]*과)?$',
  );
  static final _workplaceKind = RegExp(r'(?:요양병원|병원|의원|의료원|요양원|요양센터|복지센터|센터)$');

  /// A posting's title, led by the workplace's name if it does not say where.
  static String jobTitle(String title, String company) {
    final clean = cleanTitle(title, company);
    final name = organization(company);
    if (name.isEmpty) return clean;
    final bareTitle = _bare(clean);
    // "한빛의원" is named by "한빛에서 간호사를 모십니다" too.
    final stem = _bare(name).replaceFirst(_workplaceKind, '');
    if (bareTitle.contains(_bare(name)) ||
        (stem.length >= 2 && bareTitle.contains(stem))) {
      return clean;
    }
    final namesWorkplace = _workplace
        .allMatches(clean)
        .any((match) => !_genericName.hasMatch(match.group(1)!));
    return namesWorkplace ? clean : '$name $clean';
  }

  /// What a posting without a last day says instead, or null for one with.
  static String? openEnd(JobPosting job) => switch (job.closing) {
    _ when job.deadline != null => null,
    JobCloseType.onHire => '채용 시까지',
    JobCloseType.ongoing => '상시 채용',
    JobCloseType.fixed || JobCloseType.unknown => job.closeLabel,
  };

  /// "수도권 · 병원·의원", for postings from those regions and employers.
  static String conditions(
    Set<WorkRegion> regions,
    Set<FacilityType> facilities,
  ) {
    final ordered = [
      for (final type in FacilityType.values)
        if (facilities.contains(type)) type.displayName,
    ];
    return [
      WidgetRegions.label(regions),
      if (ordered.length == 1) ordered.single,
      if (ordered.length > 1) '${ordered.first} 외 ${ordered.length - 1}',
    ].join(' · ');
  }

  /// What the new-postings widget is called: by its one kind of employer, or
  /// by its region alone.
  static String newJobsTitle(
    Set<WorkRegion> regions,
    Set<FacilityType> facilities,
  ) => [
    WidgetRegions.label(regions),
    if (facilities.length == 1) facilities.single.displayName,
    '새 공고',
  ].join(' ');

  static String facilityCodes(Set<FacilityType> facilities) => [
    for (final type in FacilityType.values)
      if (facilities.contains(type)) type.code,
  ].join(',');

  static String _line(String text) => text.replaceAll(_spaces, ' ').trim();

  static String _bare(String text) => text.replaceAll(_spaces, '');
}

/// The regions a widget can follow: the whole country, the areas people
/// commute within, or one region.
abstract final class WidgetRegions {
  static const groups = <String, Set<WorkRegion>>{
    '전국': {},
    '수도권': {WorkRegion.seoul, WorkRegion.gyeonggi, WorkRegion.incheon},
    '부울경': {WorkRegion.busan, WorkRegion.ulsan, WorkRegion.gyeongnam},
    '대구·경북': {WorkRegion.daegu, WorkRegion.gyeongbuk},
    '광주·전남': {WorkRegion.gwangju, WorkRegion.jeonnam},
    '충청권': {
      WorkRegion.daejeon,
      WorkRegion.sejong,
      WorkRegion.chungbuk,
      WorkRegion.chungnam,
    },
  };

  /// "수도권", "서울", or "서울 외 2곳".
  static String label(Set<WorkRegion> regions) {
    for (final MapEntry(key: name, value: group) in groups.entries) {
      if (group.length == regions.length && group.containsAll(regions)) {
        return name;
      }
    }
    final ordered = inOrder(regions);
    final first = ordered.first.displayName;
    return ordered.length == 1 ? first : '$first 외 ${ordered.length - 1}곳';
  }

  /// In the filter's order, which the widgets keep.
  static List<WorkRegion> inOrder(Set<WorkRegion> regions) => [
    for (final region in supportedJobFilterWorkRegions)
      if (regions.contains(region)) region,
  ];

  static String codes(Set<WorkRegion> regions) =>
      inOrder(regions).map((region) => region.name.toUpperCase()).join(',');
}
