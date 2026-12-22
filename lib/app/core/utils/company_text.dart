import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:flutter/widgets.dart';

/// How a company's facts read in the app.
abstract final class CompanyText {
  /// Legal forms that lead many names and say nothing about the company.
  static final _legalForm = RegExp(
    r'^(?:\((?:주|유|재|사|의|학|사복)\)|㈜|주식회사|유한회사|유한책임회사|합자회사|합명회사|'
    r'재단법인|사단법인|의료법인|학교법인|사회복지법인|협동조합)\s*',
  );
  static final _notLetterOrDigit = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  /// The name without the legal form before it: "(주)한빛" → "한빛".
  static String plainName(String name) {
    var plain = name.trim();
    while (true) {
      final next = plain.replaceFirst(_legalForm, '');
      if (next == plain) break;
      plain = next;
    }
    return plain.isEmpty ? name.trim() : plain;
  }

  /// The letter a company's mark shows.
  static String initial(String name) {
    final letters = plainName(name).replaceAll(_notLetterOrDigit, '');
    if (letters.isEmpty) return '?';
    return letters.characters.first.toUpperCase();
  }

  /// Where it is, as the job list says it: "서울 종로구".
  static String? region(Company company) {
    if (company.address.isEmpty) return null;
    final region = JobListSummary.location(company.address);
    return region == '근무지 미등록' ? null : region;
  }

  /// The address without the postal code that leads some of them, which
  /// reads as noise on screen and confuses map searches.
  static String address(Company company) =>
      company.address.replaceFirst(_postalCode, '').trim();

  static final _postalCode = RegExp(r'^(?:\(\d{5}\)|\d{5})\s*');

  /// Industry and region, the line under a company's name in lists.
  static String meta(Company company) => [
    if (company.industry.isNotEmpty) company.industry,
    ?region(company),
  ].join(' · ');

  static String count(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  static String? employees(Company company) {
    final count = company.employeeCount;
    return count == null ? null : '직원 ${CompanyText.count(count)}명';
  }

  /// The homepage as a link, if it is one: servers send "www.x.com" too.
  static Uri? homepage(Company company) {
    final raw = company.homepage.trim();
    if (raw.isEmpty || raw.contains(' ')) return null;
    final withScheme = RegExp(r'^https?://', caseSensitive: false).hasMatch(raw)
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
      return null;
    }
    return uri;
  }

  /// The homepage as people read it: without the scheme or a trailing slash.
  static String homepageLabel(Uri uri) {
    final path = uri.path == '/' ? '' : uri.path;
    return '${uri.host.replaceFirst(RegExp(r'^www\.'), '')}$path';
  }
}
