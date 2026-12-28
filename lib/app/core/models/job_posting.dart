// ignore_for_file: invalid_annotation_target

import 'dart:convert';

import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/job_education_level.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_salary_type.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'job_posting.freezed.dart';
part 'job_posting.g.dart';

JobPosting jobPostingFromJson(String str) =>
    JobPosting.fromJson(json.decode(str));

String jobPostingToJson(JobPosting data) => json.encode(data.toJson());

@freezed
abstract class JobPosting with _$JobPosting {
  const factory JobPosting({
    required int id,
    @JsonKey(
      readValue: _readSourceType,
      unknownEnumValue: JobSourceType.unknown,
    )
    @Default(JobSourceType.work24)
    JobSourceType sourceType,
    @Default('') String wantedAuthNo,
    @Default(true) bool isActive,
    @JsonKey(readValue: _readTitle) @Default('?') String title,
    @JsonKey(readValue: _readCompanyName) @Default('') String companyName,
    @JsonKey(readValue: _readCompanyAddress) @Default('') String companyAddress,
    @JsonKey(readValue: _readCompanyBusiness)
    @Default('')
    String companyBusiness,
    @JsonKey(readValue: _readCompanyIndustry)
    @Default('')
    String companyIndustry,
    @JsonKey(readValue: _readJobCategory) @Default('') String jobCategory,
    @Default('') String relJobsNm,
    @JsonKey(readValue: _readDecoded) @Default('') String jobCont,
    @Default('') String receiptCloseDt,
    @JsonKey(readValue: _readEmploymentName) @Default('') String employmentName,
    @JsonKey(readValue: _readLocation) @Default('') String location,
    @JsonKey(unknownEnumValue: WorkRegion.unknown) WorkRegion? workRegion,
    @Default('') String workDistrict,
    @JsonKey(unknownEnumValue: JobEmploymentType.unknown)
    JobEmploymentType? employmentType,
    @JsonKey(readValue: _readCareerDescription)
    @Default('')
    String careerDescription,
    @JsonKey(unknownEnumValue: JobEducationLevel.unknown)
    JobEducationLevel? educationLevel,
    @JsonKey(readValue: _readEducationName) @Default('') String educationName,
    @JsonKey(readValue: _readSalaryDescription)
    @Default('')
    String salaryDescription,
    @JsonKey(unknownEnumValue: JobSalaryType.unknown) JobSalaryType? salaryType,
    @JsonKey(readValue: _readPostingUrl) @Default('') String postingUrl,
    @Default('') String collectPsncnt,
    @Default('') String forLang,
    @Default('') String major,
    @Default('') String certificate,
    @Default('') String mltsvcExcHope,
    @Default('') String compAbl,
    @Default('') String pfCond,
    @Default('') String etcPfCond,
    @Default('') String selMthd,
    @Default('') String rcptMthd,
    @Default('') String submitDoc,
    @Default('') String etcHopeCont,
    @Default('') String nearLine,
    @Default('') String workdayWorkhrCont,
    @Default('') String fourIns,
    @Default('') String retirepay,
    @Default('') String etcWelfare,
    @Default('') String disableCvntl,
    @Default('') String attachFileUrl,
    @Default(<String>[]) List<String> corpAttachList,
    @Default(<String>[]) List<String> keywordList,
    @Default('') String empChargerDpt,
    @Default('') String contactTelno,
    @Default('') String chargerFaxNo,
    DateTime? postedAt,
    DateTime? expiresAt,
    @JsonKey(unknownEnumValue: JobCloseType.unknown)
    @Default(JobCloseType.unknown)
    JobCloseType closeType,
    @Default(false) bool isBookmarked,

    /// The company that posted it, which has a page of its own.
    @JsonKey(readValue: _readCompanyId) int? companyId,

    /// Whether the user bookmarked that company. Only the detail knows.
    @JsonKey(readValue: _readCompanyBookmarked)
    @Default(false)
    bool isCompanyBookmarked,

    /// How many people work there, when the company told Work24.
    @JsonKey(readValue: _readCompanyEmployeeCount) int? companyEmployeeCount,
    DateTime? createdAt,
    DateTime? updatedAt,

    /// The day applications open, when the posting names one.
    DateTime? applicationStartOn,

    /// The days it names for what follows, as far as the server is sure of
    /// them. Only the detail knows.
    SelectionSchedule? selectionSchedule,

    /// When its source was last seen to still have it up. Null for one that has
    /// been taken down.
    DateTime? checkedAt,

    /// How far the workplace is from where the phone was, in km rounded
    /// down to 0.1, when the list was asked for near it. With the posting's
    /// address it narrows down where the person was, so it is never written
    /// out with the posting.
    @JsonKey(includeToJson: false) double? distanceKm,
  }) = _JobPosting;

  factory JobPosting.fromJson(Map<String, dynamic> json) =>
      _$JobPostingFromJson(json);
}

Object? _readSourceType(Map json, String key) {
  return json[key] ?? 'WORK24';
}

Object? _readTitle(Map json, String key) {
  return _cleanJsonString(
    _decodeHtmlEntities(_firstJsonValue(json, [key, 'wantedTitle'])),
  );
}

Object? _readDecoded(Map json, String key) => _decodeHtmlEntities(json[key]);

Object? _readCompanyName(Map json, String key) {
  // The calendar's posting names its company at the top level.
  return _cleanJsonString(
    _firstJsonValue(json, [key, 'corpNm']) ??
        _nestedJsonValue(json, 'company', 'corpNm'),
  );
}

Object? _readCompanyId(Map json, String key) {
  return json[key] ?? _nestedJsonValue(json, 'company', 'id');
}

Object? _readCompanyBookmarked(Map json, String key) {
  return json[key] ?? _nestedJsonValue(json, 'company', 'isBookmarked');
}

Object? _readCompanyEmployeeCount(Map json, String key) {
  return companyEmployees(
    json[key] ?? _nestedJsonValue(json, 'company', 'totPsncnt'),
  );
}

Object? _readCompanyAddress(Map json, String key) {
  return _firstJsonValue(json, [key]) ??
      _nestedJsonValue(json, 'company', 'corpAddr');
}

Object? _readCompanyBusiness(Map json, String key) {
  return _firstJsonValue(json, [key]) ??
      _nestedJsonValue(json, 'company', 'busiCont');
}

Object? _readCompanyIndustry(Map json, String key) {
  return _firstJsonValue(json, [key]) ??
      _nestedJsonValue(json, 'company', 'indTpCdNm');
}

Object? _readJobCategory(Map json, String key) {
  return _firstJsonValue(json, [key, 'jobsNm']);
}

Object? _readLocation(Map json, String key) {
  final location = _firstJsonValue(json, [key]);
  if (location != null) return location;

  final workRegion = json['workRegion'];
  if (workRegion is! String) return workRegion;

  final normalized = workRegion.trim().toUpperCase();
  if (_workRegionCodes.contains(normalized)) return null;

  return workRegion;
}

Object? _readCareerDescription(Map json, String key) {
  return _firstJsonValue(json, [key, 'enterTpNm']);
}

Object? _readEmploymentName(Map json, String key) {
  return _firstJsonValue(json, [key, 'empTpNm']);
}

Object? _readEducationName(Map json, String key) {
  return _firstJsonValue(json, [key, 'eduNm']);
}

Object? _readSalaryDescription(Map json, String key) {
  return _firstJsonValue(json, [key, 'salTpNm']);
}

Object? _readPostingUrl(Map json, String key) {
  return _firstJsonValue(json, [key, 'dtlRecrContUrl']);
}

Object? _firstJsonValue(Map json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is String && value.trim().isEmpty) continue;
    if (value != null) return value;
  }
  return null;
}

Object? _nestedJsonValue(Map json, String objectKey, String valueKey) {
  final object = json[objectKey];
  if (object is Map) {
    final value = object[valueKey];
    if (value is String && value.trim().isEmpty) return null;
    return value;
  }
  return null;
}

Object? _decodeHtmlEntities(Object? value) {
  if (value is! String) return value;

  return value.replaceAllMapped(_htmlEntityPattern, (match) {
    final entity = match.group(1);
    if (entity == null) return match.group(0)!;

    final decodedCodePoint = _decodeHtmlCodePoint(entity);
    if (decodedCodePoint != null) {
      return String.fromCharCode(decodedCodePoint);
    }

    return _htmlEntityNames[entity] ??
        _htmlEntityNames[entity.toLowerCase()] ??
        match.group(0)!;
  });
}

int? _decodeHtmlCodePoint(String entity) {
  if (!entity.startsWith('#')) return null;

  final isHex = entity.length > 2 && entity[1].toLowerCase() == 'x';
  final digits = isHex ? entity.substring(2) : entity.substring(1);
  final codePoint = int.tryParse(digits, radix: isHex ? 16 : 10);
  if (codePoint == null || codePoint < 0 || codePoint > 0x10FFFF) {
    return null;
  }

  return codePoint;
}

const Map<String, String> _htmlEntityNames = {
  'amp': '&',
  'apos': "'",
  'gt': '>',
  'lt': '<',
  'nbsp': ' ',
  'quot': '"',
};

final RegExp _htmlEntityPattern = RegExp(
  r'&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[a-zA-Z][a-zA-Z0-9]+);',
);

Object? _cleanJsonString(Object? value) {
  if (value is String) return value.trim();
  return value;
}

const Set<String> _workRegionCodes = {
  'SEOUL',
  'BUSAN',
  'DAEGU',
  'INCHEON',
  'GWANGJU',
  'DAEJEON',
  'ULSAN',
  'SEJONG',
  'GYEONGGI',
  'GANGWON',
  'CHUNGBUK',
  'CHUNGNAM',
  'JEONBUK',
  'JEONNAM',
  'GYEONGBUK',
  'GYEONGNAM',
  'JEJU',
  'ETC',
  'UNKNOWN',
};
