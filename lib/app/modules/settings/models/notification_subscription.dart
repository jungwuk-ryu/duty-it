import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/settings/models/subscription_keyword.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';

enum NotificationSubscriptionType {
  eventKeyword('EVENT_KEYWORD'),
  eventHost('EVENT_HOST'),
  eventType('EVENT_TYPE'),
  jobKeyword('JOB_KEYWORD'),
  jobCompany('JOB_COMPANY');

  final String serverValue;

  const NotificationSubscriptionType(this.serverValue);

  bool get isEvent =>
      this == eventKeyword || this == eventHost || this == eventType;

  bool get isJob => this == jobKeyword || this == jobCompany;

  static NotificationSubscriptionType? fromServerValue(String? value) {
    for (final type in values) {
      if (type.serverValue == value) return type;
    }
    return null;
  }
}

class NotificationCompany {
  final int id;
  final String name;

  const NotificationCompany({required this.id, required this.name});

  factory NotificationCompany.of(Company company) => NotificationCompany(
    id: company.id,
    name: company.name.isEmpty ? '회사명 없음' : company.name,
  );

  factory NotificationCompany.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final nameValue = json['name'] ?? json['corpNm'];

    return NotificationCompany(
      id: idValue is num ? idValue.toInt() : 0,
      name: nameValue?.toString().trim().isNotEmpty == true
          ? nameValue.toString()
          : '회사명 없음',
    );
  }
}

class NotificationSubscription {
  final int id;
  final NotificationSubscriptionType type;
  final String? keyword;
  final Host? host;

  /// The subscribed event type's code in the server's list, and its name.
  final String? eventTypeCode;
  final String? eventTypeName;
  final NotificationCompany? company;
  final DateTime? createdAt;

  const NotificationSubscription({
    required this.id,
    required this.type,
    this.keyword,
    this.host,
    this.eventTypeCode,
    this.eventTypeName,
    this.company,
    this.createdAt,
  });

  factory NotificationSubscription.fromJson(Map<String, dynamic> json) {
    final type = NotificationSubscriptionType.fromServerValue(
      json['type']?.toString(),
    );
    if (type == null) {
      throw FormatException('Unknown subscription type: ${json['type']}');
    }

    final hostJson = json['host'];
    final companyJson = json['company'];

    return NotificationSubscription(
      id: (json['id'] as num).toInt(),
      type: type,
      keyword: json['keyword']?.toString(),
      host: hostJson is Map
          ? Host.fromJson(Map<String, dynamic>.from(hostJson))
          : null,
      // A server before the type list sends only `eventType`.
      eventTypeCode: _text(json['eventTypeCode']) ?? _text(json['eventType']),
      eventTypeName: _text(json['eventTypeName']),
      company: companyJson is Map
          ? NotificationCompany.fromJson(Map<String, dynamic>.from(companyJson))
          : null,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    );
  }

  NotificationSubscriptionDraft toDraft() {
    return NotificationSubscriptionDraft(
      type: type,
      keyword: keyword,
      host: host,
      eventTypeCode: eventTypeCode,
      eventTypeName: eventTypeName,
      company: company,
    );
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class NotificationSubscriptionDraft {
  final NotificationSubscriptionType type;
  final String? keyword;
  final Host? host;
  final String? eventTypeCode;
  final String? eventTypeName;
  final NotificationCompany? company;

  const NotificationSubscriptionDraft({
    required this.type,
    this.keyword,
    this.host,
    this.eventTypeCode,
    this.eventTypeName,
    this.company,
  });

  String get key {
    return switch (type) {
      // Spacing, case and punctuation make no new condition, as on the server.
      NotificationSubscriptionType.eventKeyword ||
      NotificationSubscriptionType.jobKeyword =>
        '${type.serverValue}:${SubscriptionKeyword.identity(keyword ?? '')}',
      NotificationSubscriptionType.eventHost =>
        '${type.serverValue}:${host?.id ?? 0}',
      NotificationSubscriptionType.eventType =>
        '${type.serverValue}:${eventTypeCode ?? ''}',
      NotificationSubscriptionType.jobCompany =>
        '${type.serverValue}:${company?.id ?? 0}',
    };
  }

  String get label {
    return switch (type) {
      NotificationSubscriptionType.eventKeyword ||
      NotificationSubscriptionType.jobKeyword =>
        keyword?.trim().isNotEmpty == true ? keyword!.trim() : '키워드 없음',
      NotificationSubscriptionType.eventHost => host?.name ?? '주최 없음',
      NotificationSubscriptionType.eventType =>
        eventTypeName ??
            EventTypeCatalogService.nameFor(eventTypeCode ?? 'ETC'),
      NotificationSubscriptionType.jobCompany => company?.name ?? '회사 없음',
    };
  }

  Map<String, dynamic> toCreateJson() {
    return {
      'type': type.serverValue,
      if (keyword?.trim().isNotEmpty == true) 'keyword': keyword!.trim(),
      if (host != null) 'hostId': host!.id,
      // The server reads the exact `eventTypeCode`; one before the type list
      // reads `eventType`, where the app offers only the built-in types.
      if (eventTypeCode != null) ...{
        'eventTypeCode': eventTypeCode,
        'eventType': eventTypeCode,
      },
      if (company != null) 'companyId': company!.id,
    };
  }
}
