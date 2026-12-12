// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'company.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Company _$CompanyFromJson(Map<String, dynamic> json) => _Company(
  id: (json['id'] as num).toInt(),
  name: _readName(json, 'name') as String? ?? '',
  industry: _readIndustry(json, 'industry') as String? ?? '',
  size: _readSize(json, 'size') as String? ?? '',
  address: _readAddress(json, 'address') as String? ?? '',
  business: _readBusiness(json, 'business') as String? ?? '',
  homepage: _readHomepage(json, 'homepage') as String? ?? '',
  representative: _readRepresentative(json, 'representative') as String? ?? '',
  employeeCount: (_readEmployeeCount(json, 'employeeCount') as num?)?.toInt(),
  activeJobPostingCount: (json['activeJobPostingCount'] as num?)?.toInt(),
  bookmarkCount: (json['bookmarkCount'] as num?)?.toInt(),
  isBookmarked: json['isBookmarked'] as bool? ?? false,
);

Map<String, dynamic> _$CompanyToJson(_Company instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'industry': instance.industry,
  'size': instance.size,
  'address': instance.address,
  'business': instance.business,
  'homepage': instance.homepage,
  'representative': instance.representative,
  'employeeCount': instance.employeeCount,
  'activeJobPostingCount': instance.activeJobPostingCount,
  'bookmarkCount': instance.bookmarkCount,
  'isBookmarked': instance.isBookmarked,
};
