// ignore_for_file: invalid_annotation_target

import 'package:freezed_annotation/freezed_annotation.dart';

part 'company.freezed.dart';
part 'company.g.dart';

/// A company that posts nursing jobs: what the lists show of it, and what its
/// own page adds.
@freezed
abstract class Company with _$Company {
  const factory Company({
    required int id,
    @JsonKey(readValue: _readName) @Default('') String name,
    @JsonKey(readValue: _readIndustry) @Default('') String industry,
    @JsonKey(readValue: _readSize) @Default('') String size,
    @JsonKey(readValue: _readAddress) @Default('') String address,
    @JsonKey(readValue: _readBusiness) @Default('') String business,
    @JsonKey(readValue: _readHomepage) @Default('') String homepage,
    @JsonKey(readValue: _readRepresentative) @Default('') String representative,
    @JsonKey(readValue: _readEmployeeCount) int? employeeCount,

    /// The postings the job list shows for it now. Unknown (null) from a
    /// server that does not count them yet.
    int? activeJobPostingCount,

    /// How many people bookmarked it. Only its own page has it.
    int? bookmarkCount,
    @Default(false) bool isBookmarked,
  }) = _Company;

  factory Company.fromJson(Map<String, dynamic> json) =>
      _$CompanyFromJson(json);
}

/// A page of companies, as the company search gives them.
class CompanyPage {
  const CompanyPage({
    required this.companies,
    required this.hasNext,
    required this.total,
  });

  final List<Company> companies;
  final bool hasNext;
  final int total;

  factory CompanyPage.fromJson(Map<String, dynamic> json) {
    final content = json['content'];
    final pageInfo = json['pageInfo'];
    final companies = content is List
        ? [
            for (final item in content)
              if (item is Map) Company.fromJson(Map<String, dynamic>.from(item)),
          ]
        : const <Company>[];
    final pageNumber = pageInfo is Map ? _int(pageInfo['pageNumber']) : null;
    final totalPages = pageInfo is Map ? _int(pageInfo['totalPages']) : null;
    final total = pageInfo is Map ? _int(pageInfo['totalElements']) : null;
    return CompanyPage(
      companies: companies,
      hasNext: pageNumber != null && totalPages != null
          ? pageNumber + 1 < totalPages
          : false,
      total: total ?? companies.length,
    );
  }

  static int? _int(Object? value) => value is num ? value.toInt() : null;
}

Object? _readName(Map json, String key) => _text(json[key] ?? json['corpNm']);
Object? _readIndustry(Map json, String key) =>
    _text(json[key] ?? json['indTpCdNm']);
Object? _readSize(Map json, String key) => _text(json[key] ?? json['busiSize']);
Object? _readAddress(Map json, String key) =>
    _text(json[key] ?? json['corpAddr']);
Object? _readBusiness(Map json, String key) =>
    _text(json[key] ?? json['busiCont']);
Object? _readHomepage(Map json, String key) =>
    _text(json[key] ?? json['homePg']);
Object? _readRepresentative(Map json, String key) =>
    _text(json[key] ?? json['reperNm']);
Object? _readEmployeeCount(Map json, String key) =>
    companyEmployees(json[key] ?? json['totPsncnt']);

/// How many people work at a company, or null when it did not say. More than
/// the largest hospitals have is the count of the group that owns it.
int? companyEmployees(Object? value) =>
    value is num && value > 0 && value <= 12000 ? value.toInt() : null;

/// Server text comes untrimmed, and an empty value, or a mere "." or "-",
/// means none.
Object? _text(Object? value) {
  if (value is! String) return value?.toString();
  final trimmed = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  return _letterOrDigit.hasMatch(trimmed) ? trimmed : null;
}

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
