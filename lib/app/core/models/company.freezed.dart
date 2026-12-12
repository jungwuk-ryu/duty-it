// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'company.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Company {

 int get id;@JsonKey(readValue: _readName) String get name;@JsonKey(readValue: _readIndustry) String get industry;@JsonKey(readValue: _readSize) String get size;@JsonKey(readValue: _readAddress) String get address;@JsonKey(readValue: _readBusiness) String get business;@JsonKey(readValue: _readHomepage) String get homepage;@JsonKey(readValue: _readRepresentative) String get representative;@JsonKey(readValue: _readEmployeeCount) int? get employeeCount;/// The postings the job list shows for it now. Unknown (null) from a
/// server that does not count them yet.
 int? get activeJobPostingCount;/// How many people bookmarked it. Only its own page has it.
 int? get bookmarkCount; bool get isBookmarked;
/// Create a copy of Company
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanyCopyWith<Company> get copyWith => _$CompanyCopyWithImpl<Company>(this as Company, _$identity);

  /// Serializes this Company to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Company;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Company&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.industry, _this.industry) || other.industry == _this.industry)&&(identical(other.size, _this.size) || other.size == _this.size)&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.business, _this.business) || other.business == _this.business)&&(identical(other.homepage, _this.homepage) || other.homepage == _this.homepage)&&(identical(other.representative, _this.representative) || other.representative == _this.representative)&&(identical(other.employeeCount, _this.employeeCount) || other.employeeCount == _this.employeeCount)&&(identical(other.activeJobPostingCount, _this.activeJobPostingCount) || other.activeJobPostingCount == _this.activeJobPostingCount)&&(identical(other.bookmarkCount, _this.bookmarkCount) || other.bookmarkCount == _this.bookmarkCount)&&(identical(other.isBookmarked, _this.isBookmarked) || other.isBookmarked == _this.isBookmarked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Company;
  return Object.hash(runtimeType,_this.id,_this.name,_this.industry,_this.size,_this.address,_this.business,_this.homepage,_this.representative,_this.employeeCount,_this.activeJobPostingCount,_this.bookmarkCount,_this.isBookmarked);
}

@override
String toString() {
  final _this = this as Company;
  return 'Company(id: ${_this.id}, name: ${_this.name}, industry: ${_this.industry}, size: ${_this.size}, address: ${_this.address}, business: ${_this.business}, homepage: ${_this.homepage}, representative: ${_this.representative}, employeeCount: ${_this.employeeCount}, activeJobPostingCount: ${_this.activeJobPostingCount}, bookmarkCount: ${_this.bookmarkCount}, isBookmarked: ${_this.isBookmarked})';
}


}

/// @nodoc
abstract mixin class $CompanyCopyWith<$Res>  {
  factory $CompanyCopyWith(Company value, $Res Function(Company) _then) = _$CompanyCopyWithImpl;
@useResult
$Res call({
 int id,@JsonKey(readValue: _readName) String name,@JsonKey(readValue: _readIndustry) String industry,@JsonKey(readValue: _readSize) String size,@JsonKey(readValue: _readAddress) String address,@JsonKey(readValue: _readBusiness) String business,@JsonKey(readValue: _readHomepage) String homepage,@JsonKey(readValue: _readRepresentative) String representative,@JsonKey(readValue: _readEmployeeCount) int? employeeCount, int? activeJobPostingCount, int? bookmarkCount, bool isBookmarked
});




}
/// @nodoc
class _$CompanyCopyWithImpl<$Res>
    implements $CompanyCopyWith<$Res> {
  _$CompanyCopyWithImpl(this._self, this._then);

  final Company _self;
  final $Res Function(Company) _then;

/// Create a copy of Company
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? industry = null,Object? size = null,Object? address = null,Object? business = null,Object? homepage = null,Object? representative = null,Object? employeeCount = freezed,Object? activeJobPostingCount = freezed,Object? bookmarkCount = freezed,Object? isBookmarked = null,}) {
  return _then(Company(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,industry: null == industry ? _self.industry : industry // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,business: null == business ? _self.business : business // ignore: cast_nullable_to_non_nullable
as String,homepage: null == homepage ? _self.homepage : homepage // ignore: cast_nullable_to_non_nullable
as String,representative: null == representative ? _self.representative : representative // ignore: cast_nullable_to_non_nullable
as String,employeeCount: freezed == employeeCount ? _self.employeeCount : employeeCount // ignore: cast_nullable_to_non_nullable
as int?,activeJobPostingCount: freezed == activeJobPostingCount ? _self.activeJobPostingCount : activeJobPostingCount // ignore: cast_nullable_to_non_nullable
as int?,bookmarkCount: freezed == bookmarkCount ? _self.bookmarkCount : bookmarkCount // ignore: cast_nullable_to_non_nullable
as int?,isBookmarked: null == isBookmarked ? _self.isBookmarked : isBookmarked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [Company].
extension CompanyPatterns on Company {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Company value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Company() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Company value)  $default,){
final _that = this;
switch (_that) {
case _Company():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Company value)?  $default,){
final _that = this;
switch (_that) {
case _Company() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id, @JsonKey(readValue: _readName)  String name, @JsonKey(readValue: _readIndustry)  String industry, @JsonKey(readValue: _readSize)  String size, @JsonKey(readValue: _readAddress)  String address, @JsonKey(readValue: _readBusiness)  String business, @JsonKey(readValue: _readHomepage)  String homepage, @JsonKey(readValue: _readRepresentative)  String representative, @JsonKey(readValue: _readEmployeeCount)  int? employeeCount,  int? activeJobPostingCount,  int? bookmarkCount,  bool isBookmarked)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Company() when $default != null:
return $default(_that.id,_that.name,_that.industry,_that.size,_that.address,_that.business,_that.homepage,_that.representative,_that.employeeCount,_that.activeJobPostingCount,_that.bookmarkCount,_that.isBookmarked);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id, @JsonKey(readValue: _readName)  String name, @JsonKey(readValue: _readIndustry)  String industry, @JsonKey(readValue: _readSize)  String size, @JsonKey(readValue: _readAddress)  String address, @JsonKey(readValue: _readBusiness)  String business, @JsonKey(readValue: _readHomepage)  String homepage, @JsonKey(readValue: _readRepresentative)  String representative, @JsonKey(readValue: _readEmployeeCount)  int? employeeCount,  int? activeJobPostingCount,  int? bookmarkCount,  bool isBookmarked)  $default,) {final _that = this;
switch (_that) {
case _Company():
return $default(_that.id,_that.name,_that.industry,_that.size,_that.address,_that.business,_that.homepage,_that.representative,_that.employeeCount,_that.activeJobPostingCount,_that.bookmarkCount,_that.isBookmarked);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id, @JsonKey(readValue: _readName)  String name, @JsonKey(readValue: _readIndustry)  String industry, @JsonKey(readValue: _readSize)  String size, @JsonKey(readValue: _readAddress)  String address, @JsonKey(readValue: _readBusiness)  String business, @JsonKey(readValue: _readHomepage)  String homepage, @JsonKey(readValue: _readRepresentative)  String representative, @JsonKey(readValue: _readEmployeeCount)  int? employeeCount,  int? activeJobPostingCount,  int? bookmarkCount,  bool isBookmarked)?  $default,) {final _that = this;
switch (_that) {
case _Company() when $default != null:
return $default(_that.id,_that.name,_that.industry,_that.size,_that.address,_that.business,_that.homepage,_that.representative,_that.employeeCount,_that.activeJobPostingCount,_that.bookmarkCount,_that.isBookmarked);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Company implements Company {
  const _Company({required this.id, @JsonKey(readValue: _readName) this.name = '', @JsonKey(readValue: _readIndustry) this.industry = '', @JsonKey(readValue: _readSize) this.size = '', @JsonKey(readValue: _readAddress) this.address = '', @JsonKey(readValue: _readBusiness) this.business = '', @JsonKey(readValue: _readHomepage) this.homepage = '', @JsonKey(readValue: _readRepresentative) this.representative = '', @JsonKey(readValue: _readEmployeeCount) this.employeeCount, this.activeJobPostingCount, this.bookmarkCount, this.isBookmarked = false});
  factory _Company.fromJson(Map<String, dynamic> json) => _$CompanyFromJson(json);

@override final  int id;
@override@JsonKey(readValue: _readName) final  String name;
@override@JsonKey(readValue: _readIndustry) final  String industry;
@override@JsonKey(readValue: _readSize) final  String size;
@override@JsonKey(readValue: _readAddress) final  String address;
@override@JsonKey(readValue: _readBusiness) final  String business;
@override@JsonKey(readValue: _readHomepage) final  String homepage;
@override@JsonKey(readValue: _readRepresentative) final  String representative;
@override@JsonKey(readValue: _readEmployeeCount) final  int? employeeCount;
/// The postings the job list shows for it now. Unknown (null) from a
/// server that does not count them yet.
@override final  int? activeJobPostingCount;
/// How many people bookmarked it. Only its own page has it.
@override final  int? bookmarkCount;
@override@JsonKey() final  bool isBookmarked;

/// Create a copy of Company
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CompanyCopyWith<_Company> get copyWith => __$CompanyCopyWithImpl<_Company>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CompanyToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Company&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.industry, industry) || other.industry == industry)&&(identical(other.size, size) || other.size == size)&&(identical(other.address, address) || other.address == address)&&(identical(other.business, business) || other.business == business)&&(identical(other.homepage, homepage) || other.homepage == homepage)&&(identical(other.representative, representative) || other.representative == representative)&&(identical(other.employeeCount, employeeCount) || other.employeeCount == employeeCount)&&(identical(other.activeJobPostingCount, activeJobPostingCount) || other.activeJobPostingCount == activeJobPostingCount)&&(identical(other.bookmarkCount, bookmarkCount) || other.bookmarkCount == bookmarkCount)&&(identical(other.isBookmarked, isBookmarked) || other.isBookmarked == isBookmarked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,industry,size,address,business,homepage,representative,employeeCount,activeJobPostingCount,bookmarkCount,isBookmarked);
}

@override
String toString() {
    return 'Company(id: $id, name: $name, industry: $industry, size: $size, address: $address, business: $business, homepage: $homepage, representative: $representative, employeeCount: $employeeCount, activeJobPostingCount: $activeJobPostingCount, bookmarkCount: $bookmarkCount, isBookmarked: $isBookmarked)';
}


}

/// @nodoc
abstract mixin class _$CompanyCopyWith<$Res> implements $CompanyCopyWith<$Res> {
  factory _$CompanyCopyWith(_Company value, $Res Function(_Company) _then) = __$CompanyCopyWithImpl;
@override @useResult
$Res call({
 int id,@JsonKey(readValue: _readName) String name,@JsonKey(readValue: _readIndustry) String industry,@JsonKey(readValue: _readSize) String size,@JsonKey(readValue: _readAddress) String address,@JsonKey(readValue: _readBusiness) String business,@JsonKey(readValue: _readHomepage) String homepage,@JsonKey(readValue: _readRepresentative) String representative,@JsonKey(readValue: _readEmployeeCount) int? employeeCount, int? activeJobPostingCount, int? bookmarkCount, bool isBookmarked
});




}
/// @nodoc
class __$CompanyCopyWithImpl<$Res>
    implements _$CompanyCopyWith<$Res> {
  __$CompanyCopyWithImpl(this._self, this._then);

  final _Company _self;
  final $Res Function(_Company) _then;

/// Create a copy of Company
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? industry = null,Object? size = null,Object? address = null,Object? business = null,Object? homepage = null,Object? representative = null,Object? employeeCount = freezed,Object? activeJobPostingCount = freezed,Object? bookmarkCount = freezed,Object? isBookmarked = null,}) {
  return _then(_Company(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,industry: null == industry ? _self.industry : industry // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,business: null == business ? _self.business : business // ignore: cast_nullable_to_non_nullable
as String,homepage: null == homepage ? _self.homepage : homepage // ignore: cast_nullable_to_non_nullable
as String,representative: null == representative ? _self.representative : representative // ignore: cast_nullable_to_non_nullable
as String,employeeCount: freezed == employeeCount ? _self.employeeCount : employeeCount // ignore: cast_nullable_to_non_nullable
as int?,activeJobPostingCount: freezed == activeJobPostingCount ? _self.activeJobPostingCount : activeJobPostingCount // ignore: cast_nullable_to_non_nullable
as int?,bookmarkCount: freezed == bookmarkCount ? _self.bookmarkCount : bookmarkCount // ignore: cast_nullable_to_non_nullable
as int?,isBookmarked: null == isBookmarked ? _self.isBookmarked : isBookmarked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
