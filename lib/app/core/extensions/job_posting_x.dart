import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/address_text.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:flutter/material.dart';

extension JobPostingX on JobPosting {
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// The time in Korea now, whose dates postings are told in.
  static DateTime get now => clock().toUtc().seoulWallTime;

  // Deadlines are Korean dates, whatever time zone the device is set to.
  static int _daysUntil(DateTime date) => kstDaysUntil(date, now: clock());

  bool get isClosed {
    if (!isActive) return true;

    final receiptCloseDate = _receiptCloseDateText;
    if (receiptCloseDate != null) {
      if (_isOngoingText(receiptCloseDate) || _isOnHireText(receiptCloseDate)) {
        return false;
      }

      final targetDate = _parseReceiptCloseDate(receiptCloseDate);
      if (targetDate == null) return false;

      return _daysUntil(targetDate) < 0;
    }

    switch (closeType) {
      case JobCloseType.onHire:
      case JobCloseType.ongoing:
        return false;
      case JobCloseType.fixed:
      case JobCloseType.unknown:
        final targetDate = expiresAt;
        if (targetDate == null) return false;

        return _daysUntil(targetDate) < 0;
    }
  }

  FacilityType get facilityType => FacilityType.of(
    company: companyName,
    title: title,
    industry: companyIndustry,
  );

  /// When applications close, or null for a posting that takes them until it
  /// hires or all year. A posting's date comes without a time, as midnight;
  /// one that has a time keeps it.
  DateTime? get deadline {
    final receiptCloseDate = _receiptCloseDateText;
    if (receiptCloseDate != null) {
      final day = _parseReceiptCloseDate(receiptCloseDate);
      final expiry = expiresAt;
      return day != null &&
              expiry != null &&
              DateUtils.isSameDay(day, expiry.seoulWallTime)
          ? expiry
          : day;
    }
    return switch (closeType) {
      JobCloseType.onHire || JobCloseType.ongoing => null,
      JobCloseType.fixed || JobCloseType.unknown => expiresAt,
    };
  }

  /// How applications end. Unknown when the posting does not say.
  JobCloseType get closing {
    final receiptCloseDate = _receiptCloseDateText;
    if (receiptCloseDate == null) {
      return closeType == JobCloseType.unknown && expiresAt != null
          ? JobCloseType.fixed
          : closeType;
    }
    if (_isOngoingText(receiptCloseDate)) return JobCloseType.ongoing;
    if (_isOnHireText(receiptCloseDate)) return JobCloseType.onHire;
    return deadline == null ? JobCloseType.unknown : JobCloseType.fixed;
  }

  /// Days until [deadline]: 0 on the day itself, below zero after it.
  int? get daysLeft {
    final deadline = this.deadline;
    return deadline == null ? null : _daysUntil(deadline);
  }

  String get locationText {
    final rawLocation = _cleanInline(location);
    if (rawLocation != null) return rawLocation;

    final region = workRegion?.displayName ?? '';
    if (region.isEmpty) return workDistrict;
    if (workDistrict.isEmpty) return region;

    return '$region $workDistrict';
  }

  /// The regions of a posting that is open in several, and has no address.
  List<String> get workplaces => JobListSummary.places(locationText);

  String get mapSearchAddress {
    if (workplaces.isNotEmpty) return '';
    return AddressText.tidy(locationText);
  }

  String get closeLabel {
    final receiptCloseDate = _receiptCloseDateText;
    if (receiptCloseDate != null) {
      if (_isOngoingText(receiptCloseDate)) {
        return '상시채용';
      }

      if (_isOnHireText(receiptCloseDate)) {
        return '채용시 마감';
      }

      final targetDate = _parseReceiptCloseDate(receiptCloseDate);
      if (targetDate == null) {
        return receiptCloseDate;
      }

      final diff = _daysUntil(targetDate);
      if (diff < 0) {
        return '마감';
      }

      return diff == 0 ? 'D-Day' : 'D - ${diff.toString().padLeft(2, '0')}';
    }

    switch (closeType) {
      case JobCloseType.onHire:
        return '채용시 마감';
      case JobCloseType.ongoing:
        return '상시채용';
      case JobCloseType.fixed:
      case JobCloseType.unknown:
        final targetDate = expiresAt;
        if (targetDate == null) {
          return '마감일 미등록';
        }

        final diff = _daysUntil(targetDate);
        if (diff < 0) {
          return '마감';
        }

        return diff == 0 ? 'D-Day' : 'D - ${diff.toString().padLeft(2, '0')}';
    }
  }

  String? get careerText {
    return _cleanInline(careerDescription);
  }

  String? get educationText {
    return _cleanInline(educationName) ??
        _cleanInline(educationLevel?.displayName ?? '');
  }

  String? get employmentTypeText {
    return _cleanInline(employmentName) ??
        _cleanInline(employmentType?.displayName ?? '');
  }

  String? get postedAtText {
    final date = postedAt;
    if (date == null) return null;
    return _formatDotDate(date);
  }

  /// Days since it was posted, or null when nobody knows.
  int? get daysPosted {
    final date = postedAt;
    return date == null ? null : -_daysUntil(date);
  }

  /// Whether [postedAt] is only the day a hospital's page was first read.
  /// Many of those pages do not say when a posting went up.
  bool get isPostedAtFirstSeen {
    final posted = postedAt;
    final created = createdAt;
    return sourceType == JobSourceType.hospital &&
        posted != null &&
        created != null &&
        DateUtils.dateOnly(created)
                .difference(DateUtils.dateOnly(posted))
                .inDays <=
            1;
  }

  /// Whether the server has all of what the posting says. The others are
  /// summaries, so what they lack may still be in the original.
  bool get isWhole => sourceType == JobSourceType.work24;

  String? get jobCategoryText {
    return _cleanInline(jobCategory);
  }

  String? get salaryText {
    return _cleanInline(salaryDescription.replaceFirst(RegExp(r',\s*$'), ''));
  }

  String? get wantedAuthNoText => _cleanInline(wantedAuthNo);

  /// 구인인증번호 is a Work24 number; other sources only carry an internal id
  /// such as `ALIO-307980`.
  bool get showsWantedAuthNo => sourceType == JobSourceType.work24;

  String get externalPostingUrl => externalPostingUri?.toString() ?? '';

  Uri? get externalPostingUri {
    final work24Uri = _work24MobilePostingUri;
    if (work24Uri != null) return work24Uri;

    final uri = Uri.tryParse(postingUrl);
    if (uri == null || !_isHttpUri(uri)) return null;

    return uri;
  }

  String? get recruitmentCountText {
    final value = _cleanInline(collectPsncnt);
    if (value == null) return null;
    if (RegExp(r'^\d+$').hasMatch(value)) return '$value명';
    return value;
  }

  String? get relatedJobText => _cleanInline(relJobsNm);

  String? get companyAddressText => _cleanInline(companyAddress);

  String? get companyBusinessText => _cleanInline(companyBusiness);

  String? get chargerDepartmentText => _cleanInline(empChargerDpt);

  /// Some numbers come with zeros where they have no area code:
  /// "0000-1544-0000".
  String? get contactTelnoText =>
      _cleanInline(contactTelno.replaceFirst(RegExp(r'^\s*0000-(?=\d)'), ''));

  String? get chargerFaxNoText => _cleanInline(chargerFaxNo);

  String? get attachFileUrlText => _cleanInline(attachFileUrl);

  String? get _receiptCloseDateText => _cleanInline(receiptCloseDt);

  Uri? get _work24MobilePostingUri {
    final authNo = wantedAuthNoText ?? _wantedAuthNoFromPostingUrl;
    if (authNo == null) return null;

    final uri = Uri.tryParse(postingUrl);
    final host = uri?.host.toLowerCase() ?? '';
    if (sourceType != JobSourceType.work24 && !_isWork24Host(host)) {
      return null;
    }

    return Uri.https('m.work24.go.kr', '/wk/a/b/1500/empDetailAuthView.do', {
      'infoTypeCd': 'VALIDATION',
      'infoTypeGroup': 'tb_workinfoworknet',
      'wantedAuthNo': authNo,
    });
  }

  String? get _wantedAuthNoFromPostingUrl {
    final uri = Uri.tryParse(postingUrl);
    if (uri == null || !_isWork24Host(uri.host)) {
      return null;
    }

    return _cleanInline(uri.queryParameters['wantedAuthNo']);
  }

  static bool _isHttpUri(Uri uri) {
    return (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.hasAuthority &&
        uri.host.isNotEmpty;
  }

  static bool _isWork24Host(String host) {
    final normalized = host.toLowerCase();
    return normalized == 'work24.go.kr' || normalized.endsWith('.work24.go.kr');
  }

  static bool _isOnHireText(String value) {
    return value.replaceAll(' ', '').contains('채용시');
  }

  static bool _isOngoingText(String value) {
    return value.contains('상시');
  }

  static String _formatDotDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}.$month.$day';
  }

  static DateTime? _parseReceiptCloseDate(String value) {
    final compact = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (compact.length != 8) return null;

    final year = int.tryParse(compact.substring(0, 4));
    final month = int.tryParse(compact.substring(4, 6));
    final day = int.tryParse(compact.substring(6, 8));
    if (year == null || month == null || day == null) return null;

    // November 31 does not exist, and must not read as December 1.
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  static String? _cleanInline(String? value) {
    final cleaned = value
        ?.replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned == null || cleaned.isEmpty || _isEmptyInformation(cleaned)) {
      return null;
    }

    return cleaned;
  }

  static bool _isEmptyInformation(String value) {
    final normalized = value.replaceAll(RegExp(r'[\s,()/-]'), '');
    return normalized.isEmpty || normalized == '없음' || normalized == '해당없음';
  }
}
