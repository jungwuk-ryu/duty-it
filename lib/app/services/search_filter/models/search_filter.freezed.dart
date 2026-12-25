// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'search_filter.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SearchFilter implements DiagnosticableTreeMixin {

/// The chosen event types, by their codes in the server's list.
@JsonKey(readValue: _readTypeCodes) Set<String> get typeCodes; Host? get host; bool get showEnded; DateTime? get eventDateFrom; DateTime? get eventDateTo;@JsonKey(unknownEnumValue: RecruitmentFilter.all) RecruitmentFilter get recruitment; DateTime? get recruitmentDateFrom; DateTime? get recruitmentDateTo;
/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SearchFilterCopyWith<SearchFilter> get copyWith => _$SearchFilterCopyWithImpl<SearchFilter>(this as SearchFilter, _$identity);

  /// Serializes this SearchFilter to a JSON map.
  Map<String, dynamic> toJson();

@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as SearchFilter;
  properties
    ..add(DiagnosticsProperty('type', 'SearchFilter'))
    ..add(DiagnosticsProperty('typeCodes', _this.typeCodes))..add(DiagnosticsProperty('host', _this.host))..add(DiagnosticsProperty('showEnded', _this.showEnded))..add(DiagnosticsProperty('eventDateFrom', _this.eventDateFrom))..add(DiagnosticsProperty('eventDateTo', _this.eventDateTo))..add(DiagnosticsProperty('recruitment', _this.recruitment))..add(DiagnosticsProperty('recruitmentDateFrom', _this.recruitmentDateFrom))..add(DiagnosticsProperty('recruitmentDateTo', _this.recruitmentDateTo));
}

@override
bool operator ==(Object other) {
  final _this = this as SearchFilter;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SearchFilter&&const DeepCollectionEquality().equals(other.typeCodes, _this.typeCodes)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.showEnded, _this.showEnded) || other.showEnded == _this.showEnded)&&(identical(other.eventDateFrom, _this.eventDateFrom) || other.eventDateFrom == _this.eventDateFrom)&&(identical(other.eventDateTo, _this.eventDateTo) || other.eventDateTo == _this.eventDateTo)&&(identical(other.recruitment, _this.recruitment) || other.recruitment == _this.recruitment)&&(identical(other.recruitmentDateFrom, _this.recruitmentDateFrom) || other.recruitmentDateFrom == _this.recruitmentDateFrom)&&(identical(other.recruitmentDateTo, _this.recruitmentDateTo) || other.recruitmentDateTo == _this.recruitmentDateTo));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SearchFilter;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.typeCodes),_this.host,_this.showEnded,_this.eventDateFrom,_this.eventDateTo,_this.recruitment,_this.recruitmentDateFrom,_this.recruitmentDateTo);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as SearchFilter;
  return 'SearchFilter(typeCodes: ${_this.typeCodes}, host: ${_this.host}, showEnded: ${_this.showEnded}, eventDateFrom: ${_this.eventDateFrom}, eventDateTo: ${_this.eventDateTo}, recruitment: ${_this.recruitment}, recruitmentDateFrom: ${_this.recruitmentDateFrom}, recruitmentDateTo: ${_this.recruitmentDateTo})';
}


}

/// @nodoc
abstract mixin class $SearchFilterCopyWith<$Res>  {
  factory $SearchFilterCopyWith(SearchFilter value, $Res Function(SearchFilter) _then) = _$SearchFilterCopyWithImpl;
@useResult
$Res call({
@JsonKey(readValue: _readTypeCodes) Set<String> typeCodes, Host? host, bool showEnded, DateTime? eventDateFrom, DateTime? eventDateTo,@JsonKey(unknownEnumValue: RecruitmentFilter.all) RecruitmentFilter recruitment, DateTime? recruitmentDateFrom, DateTime? recruitmentDateTo
});


$HostCopyWith<$Res>? get host;

}
/// @nodoc
class _$SearchFilterCopyWithImpl<$Res>
    implements $SearchFilterCopyWith<$Res> {
  _$SearchFilterCopyWithImpl(this._self, this._then);

  final SearchFilter _self;
  final $Res Function(SearchFilter) _then;

/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? typeCodes = null,Object? host = freezed,Object? showEnded = null,Object? eventDateFrom = freezed,Object? eventDateTo = freezed,Object? recruitment = null,Object? recruitmentDateFrom = freezed,Object? recruitmentDateTo = freezed,}) {
  return _then(SearchFilter(
typeCodes: null == typeCodes ? _self.typeCodes : typeCodes // ignore: cast_nullable_to_non_nullable
as Set<String>,host: freezed == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as Host?,showEnded: null == showEnded ? _self.showEnded : showEnded // ignore: cast_nullable_to_non_nullable
as bool,eventDateFrom: freezed == eventDateFrom ? _self.eventDateFrom : eventDateFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,eventDateTo: freezed == eventDateTo ? _self.eventDateTo : eventDateTo // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitment: null == recruitment ? _self.recruitment : recruitment // ignore: cast_nullable_to_non_nullable
as RecruitmentFilter,recruitmentDateFrom: freezed == recruitmentDateFrom ? _self.recruitmentDateFrom : recruitmentDateFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentDateTo: freezed == recruitmentDateTo ? _self.recruitmentDateTo : recruitmentDateTo // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}
/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HostCopyWith<$Res>? get host {
    if (_self.host == null) {
    return null;
  }

  return $HostCopyWith<$Res>(_self.host!, (value) {
    return _then(_self.copyWith(host: value));
  });
}
}


/// Adds pattern-matching-related methods to [SearchFilter].
extension SearchFilterPatterns on SearchFilter {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SearchFilter value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SearchFilter() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SearchFilter value)  $default,){
final _that = this;
switch (_that) {
case _SearchFilter():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SearchFilter value)?  $default,){
final _that = this;
switch (_that) {
case _SearchFilter() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(readValue: _readTypeCodes)  Set<String> typeCodes,  Host? host,  bool showEnded,  DateTime? eventDateFrom,  DateTime? eventDateTo, @JsonKey(unknownEnumValue: RecruitmentFilter.all)  RecruitmentFilter recruitment,  DateTime? recruitmentDateFrom,  DateTime? recruitmentDateTo)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SearchFilter() when $default != null:
return $default(_that.typeCodes,_that.host,_that.showEnded,_that.eventDateFrom,_that.eventDateTo,_that.recruitment,_that.recruitmentDateFrom,_that.recruitmentDateTo);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(readValue: _readTypeCodes)  Set<String> typeCodes,  Host? host,  bool showEnded,  DateTime? eventDateFrom,  DateTime? eventDateTo, @JsonKey(unknownEnumValue: RecruitmentFilter.all)  RecruitmentFilter recruitment,  DateTime? recruitmentDateFrom,  DateTime? recruitmentDateTo)  $default,) {final _that = this;
switch (_that) {
case _SearchFilter():
return $default(_that.typeCodes,_that.host,_that.showEnded,_that.eventDateFrom,_that.eventDateTo,_that.recruitment,_that.recruitmentDateFrom,_that.recruitmentDateTo);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(readValue: _readTypeCodes)  Set<String> typeCodes,  Host? host,  bool showEnded,  DateTime? eventDateFrom,  DateTime? eventDateTo, @JsonKey(unknownEnumValue: RecruitmentFilter.all)  RecruitmentFilter recruitment,  DateTime? recruitmentDateFrom,  DateTime? recruitmentDateTo)?  $default,) {final _that = this;
switch (_that) {
case _SearchFilter() when $default != null:
return $default(_that.typeCodes,_that.host,_that.showEnded,_that.eventDateFrom,_that.eventDateTo,_that.recruitment,_that.recruitmentDateFrom,_that.recruitmentDateTo);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SearchFilter extends SearchFilter with DiagnosticableTreeMixin {
  const _SearchFilter({@JsonKey(readValue: _readTypeCodes)  Set<String> typeCodes = const <String>{}, this.host, this.showEnded = true, this.eventDateFrom, this.eventDateTo, @JsonKey(unknownEnumValue: RecruitmentFilter.all) this.recruitment = RecruitmentFilter.all, this.recruitmentDateFrom, this.recruitmentDateTo}): _typeCodes = typeCodes,super._();
  factory _SearchFilter.fromJson(Map<String, dynamic> json) => _$SearchFilterFromJson(json);

/// The chosen event types, by their codes in the server's list.
 final  Set<String> _typeCodes;
/// The chosen event types, by their codes in the server's list.
@override@JsonKey(readValue: _readTypeCodes) Set<String> get typeCodes {
  if (_typeCodes is EqualUnmodifiableSetView) return _typeCodes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_typeCodes);
}

@override final  Host? host;
@override@JsonKey() final  bool showEnded;
@override final  DateTime? eventDateFrom;
@override final  DateTime? eventDateTo;
@override@JsonKey(unknownEnumValue: RecruitmentFilter.all) final  RecruitmentFilter recruitment;
@override final  DateTime? recruitmentDateFrom;
@override final  DateTime? recruitmentDateTo;

/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SearchFilterCopyWith<_SearchFilter> get copyWith => __$SearchFilterCopyWithImpl<_SearchFilter>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SearchFilterToJson(this, );
}
@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'SearchFilter'))
    ..add(DiagnosticsProperty('typeCodes', typeCodes))..add(DiagnosticsProperty('host', host))..add(DiagnosticsProperty('showEnded', showEnded))..add(DiagnosticsProperty('eventDateFrom', eventDateFrom))..add(DiagnosticsProperty('eventDateTo', eventDateTo))..add(DiagnosticsProperty('recruitment', recruitment))..add(DiagnosticsProperty('recruitmentDateFrom', recruitmentDateFrom))..add(DiagnosticsProperty('recruitmentDateTo', recruitmentDateTo));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SearchFilter&&const DeepCollectionEquality().equals(other.typeCodes, _typeCodes)&&(identical(other.host, host) || other.host == host)&&(identical(other.showEnded, showEnded) || other.showEnded == showEnded)&&(identical(other.eventDateFrom, eventDateFrom) || other.eventDateFrom == eventDateFrom)&&(identical(other.eventDateTo, eventDateTo) || other.eventDateTo == eventDateTo)&&(identical(other.recruitment, recruitment) || other.recruitment == recruitment)&&(identical(other.recruitmentDateFrom, recruitmentDateFrom) || other.recruitmentDateFrom == recruitmentDateFrom)&&(identical(other.recruitmentDateTo, recruitmentDateTo) || other.recruitmentDateTo == recruitmentDateTo));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_typeCodes),host,showEnded,eventDateFrom,eventDateTo,recruitment,recruitmentDateFrom,recruitmentDateTo);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'SearchFilter(typeCodes: $typeCodes, host: $host, showEnded: $showEnded, eventDateFrom: $eventDateFrom, eventDateTo: $eventDateTo, recruitment: $recruitment, recruitmentDateFrom: $recruitmentDateFrom, recruitmentDateTo: $recruitmentDateTo)';
}


}

/// @nodoc
abstract mixin class _$SearchFilterCopyWith<$Res> implements $SearchFilterCopyWith<$Res> {
  factory _$SearchFilterCopyWith(_SearchFilter value, $Res Function(_SearchFilter) _then) = __$SearchFilterCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(readValue: _readTypeCodes) Set<String> typeCodes, Host? host, bool showEnded, DateTime? eventDateFrom, DateTime? eventDateTo,@JsonKey(unknownEnumValue: RecruitmentFilter.all) RecruitmentFilter recruitment, DateTime? recruitmentDateFrom, DateTime? recruitmentDateTo
});


@override $HostCopyWith<$Res>? get host;

}
/// @nodoc
class __$SearchFilterCopyWithImpl<$Res>
    implements _$SearchFilterCopyWith<$Res> {
  __$SearchFilterCopyWithImpl(this._self, this._then);

  final _SearchFilter _self;
  final $Res Function(_SearchFilter) _then;

/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? typeCodes = null,Object? host = freezed,Object? showEnded = null,Object? eventDateFrom = freezed,Object? eventDateTo = freezed,Object? recruitment = null,Object? recruitmentDateFrom = freezed,Object? recruitmentDateTo = freezed,}) {
  return _then(_SearchFilter(
typeCodes: null == typeCodes ? _self._typeCodes : typeCodes // ignore: cast_nullable_to_non_nullable
as Set<String>,host: freezed == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as Host?,showEnded: null == showEnded ? _self.showEnded : showEnded // ignore: cast_nullable_to_non_nullable
as bool,eventDateFrom: freezed == eventDateFrom ? _self.eventDateFrom : eventDateFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,eventDateTo: freezed == eventDateTo ? _self.eventDateTo : eventDateTo // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitment: null == recruitment ? _self.recruitment : recruitment // ignore: cast_nullable_to_non_nullable
as RecruitmentFilter,recruitmentDateFrom: freezed == recruitmentDateFrom ? _self.recruitmentDateFrom : recruitmentDateFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentDateTo: freezed == recruitmentDateTo ? _self.recruitmentDateTo : recruitmentDateTo // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

/// Create a copy of SearchFilter
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HostCopyWith<$Res>? get host {
    if (_self.host == null) {
    return null;
  }

  return $HostCopyWith<$Res>(_self.host!, (value) {
    return _then(_self.copyWith(host: value));
  });
}
}

// dart format on
