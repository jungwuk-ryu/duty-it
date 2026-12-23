// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'job_filter.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$JobFilter {

 Set<JobCareerFilter> get careerFilters; Set<WorkRegion> get workRegions; Set<JobEmploymentType> get employmentTypes; Set<FacilityType> get facilityTypes;/// The shifts someone would work. Empty for any, told or not.
 Set<ShiftTime> get shifts; bool get showClosed;
/// Create a copy of JobFilter
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$JobFilterCopyWith<JobFilter> get copyWith => _$JobFilterCopyWithImpl<JobFilter>(this as JobFilter, _$identity);

  /// Serializes this JobFilter to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as JobFilter;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is JobFilter&&const DeepCollectionEquality().equals(other.careerFilters, _this.careerFilters)&&const DeepCollectionEquality().equals(other.workRegions, _this.workRegions)&&const DeepCollectionEquality().equals(other.employmentTypes, _this.employmentTypes)&&const DeepCollectionEquality().equals(other.facilityTypes, _this.facilityTypes)&&const DeepCollectionEquality().equals(other.shifts, _this.shifts)&&(identical(other.showClosed, _this.showClosed) || other.showClosed == _this.showClosed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as JobFilter;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.careerFilters),const DeepCollectionEquality().hash(_this.workRegions),const DeepCollectionEquality().hash(_this.employmentTypes),const DeepCollectionEquality().hash(_this.facilityTypes),const DeepCollectionEquality().hash(_this.shifts),_this.showClosed);
}

@override
String toString() {
  final _this = this as JobFilter;
  return 'JobFilter(careerFilters: ${_this.careerFilters}, workRegions: ${_this.workRegions}, employmentTypes: ${_this.employmentTypes}, facilityTypes: ${_this.facilityTypes}, shifts: ${_this.shifts}, showClosed: ${_this.showClosed})';
}


}

/// @nodoc
abstract mixin class $JobFilterCopyWith<$Res>  {
  factory $JobFilterCopyWith(JobFilter value, $Res Function(JobFilter) _then) = _$JobFilterCopyWithImpl;
@useResult
$Res call({
 Set<JobCareerFilter> careerFilters, Set<WorkRegion> workRegions, Set<JobEmploymentType> employmentTypes, Set<FacilityType> facilityTypes, Set<ShiftTime> shifts, bool showClosed
});




}
/// @nodoc
class _$JobFilterCopyWithImpl<$Res>
    implements $JobFilterCopyWith<$Res> {
  _$JobFilterCopyWithImpl(this._self, this._then);

  final JobFilter _self;
  final $Res Function(JobFilter) _then;

/// Create a copy of JobFilter
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? careerFilters = null,Object? workRegions = null,Object? employmentTypes = null,Object? facilityTypes = null,Object? shifts = null,Object? showClosed = null,}) {
  return _then(JobFilter(
careerFilters: null == careerFilters ? _self.careerFilters : careerFilters // ignore: cast_nullable_to_non_nullable
as Set<JobCareerFilter>,workRegions: null == workRegions ? _self.workRegions : workRegions // ignore: cast_nullable_to_non_nullable
as Set<WorkRegion>,employmentTypes: null == employmentTypes ? _self.employmentTypes : employmentTypes // ignore: cast_nullable_to_non_nullable
as Set<JobEmploymentType>,facilityTypes: null == facilityTypes ? _self.facilityTypes : facilityTypes // ignore: cast_nullable_to_non_nullable
as Set<FacilityType>,shifts: null == shifts ? _self.shifts : shifts // ignore: cast_nullable_to_non_nullable
as Set<ShiftTime>,showClosed: null == showClosed ? _self.showClosed : showClosed // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [JobFilter].
extension JobFilterPatterns on JobFilter {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _JobFilter value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _JobFilter() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _JobFilter value)  $default,){
final _that = this;
switch (_that) {
case _JobFilter():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _JobFilter value)?  $default,){
final _that = this;
switch (_that) {
case _JobFilter() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Set<JobCareerFilter> careerFilters,  Set<WorkRegion> workRegions,  Set<JobEmploymentType> employmentTypes,  Set<FacilityType> facilityTypes,  Set<ShiftTime> shifts,  bool showClosed)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _JobFilter() when $default != null:
return $default(_that.careerFilters,_that.workRegions,_that.employmentTypes,_that.facilityTypes,_that.shifts,_that.showClosed);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Set<JobCareerFilter> careerFilters,  Set<WorkRegion> workRegions,  Set<JobEmploymentType> employmentTypes,  Set<FacilityType> facilityTypes,  Set<ShiftTime> shifts,  bool showClosed)  $default,) {final _that = this;
switch (_that) {
case _JobFilter():
return $default(_that.careerFilters,_that.workRegions,_that.employmentTypes,_that.facilityTypes,_that.shifts,_that.showClosed);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Set<JobCareerFilter> careerFilters,  Set<WorkRegion> workRegions,  Set<JobEmploymentType> employmentTypes,  Set<FacilityType> facilityTypes,  Set<ShiftTime> shifts,  bool showClosed)?  $default,) {final _that = this;
switch (_that) {
case _JobFilter() when $default != null:
return $default(_that.careerFilters,_that.workRegions,_that.employmentTypes,_that.facilityTypes,_that.shifts,_that.showClosed);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _JobFilter implements JobFilter {
  const _JobFilter({ Set<JobCareerFilter> careerFilters = const <JobCareerFilter>{},  Set<WorkRegion> workRegions = const <WorkRegion>{},  Set<JobEmploymentType> employmentTypes = const <JobEmploymentType>{},  Set<FacilityType> facilityTypes = const <FacilityType>{},  Set<ShiftTime> shifts = const <ShiftTime>{}, this.showClosed = true}): _careerFilters = careerFilters,_workRegions = workRegions,_employmentTypes = employmentTypes,_facilityTypes = facilityTypes,_shifts = shifts;
  factory _JobFilter.fromJson(Map<String, dynamic> json) => _$JobFilterFromJson(json);

 final  Set<JobCareerFilter> _careerFilters;
@override@JsonKey() Set<JobCareerFilter> get careerFilters {
  if (_careerFilters is EqualUnmodifiableSetView) return _careerFilters;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_careerFilters);
}

 final  Set<WorkRegion> _workRegions;
@override@JsonKey() Set<WorkRegion> get workRegions {
  if (_workRegions is EqualUnmodifiableSetView) return _workRegions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_workRegions);
}

 final  Set<JobEmploymentType> _employmentTypes;
@override@JsonKey() Set<JobEmploymentType> get employmentTypes {
  if (_employmentTypes is EqualUnmodifiableSetView) return _employmentTypes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_employmentTypes);
}

 final  Set<FacilityType> _facilityTypes;
@override@JsonKey() Set<FacilityType> get facilityTypes {
  if (_facilityTypes is EqualUnmodifiableSetView) return _facilityTypes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_facilityTypes);
}

/// The shifts someone would work. Empty for any, told or not.
 final  Set<ShiftTime> _shifts;
/// The shifts someone would work. Empty for any, told or not.
@override@JsonKey() Set<ShiftTime> get shifts {
  if (_shifts is EqualUnmodifiableSetView) return _shifts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_shifts);
}

@override@JsonKey() final  bool showClosed;

/// Create a copy of JobFilter
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$JobFilterCopyWith<_JobFilter> get copyWith => __$JobFilterCopyWithImpl<_JobFilter>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$JobFilterToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _JobFilter&&const DeepCollectionEquality().equals(other.careerFilters, _careerFilters)&&const DeepCollectionEquality().equals(other.workRegions, _workRegions)&&const DeepCollectionEquality().equals(other.employmentTypes, _employmentTypes)&&const DeepCollectionEquality().equals(other.facilityTypes, _facilityTypes)&&const DeepCollectionEquality().equals(other.shifts, _shifts)&&(identical(other.showClosed, showClosed) || other.showClosed == showClosed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_careerFilters),const DeepCollectionEquality().hash(_workRegions),const DeepCollectionEquality().hash(_employmentTypes),const DeepCollectionEquality().hash(_facilityTypes),const DeepCollectionEquality().hash(_shifts),showClosed);
}

@override
String toString() {
    return 'JobFilter(careerFilters: $careerFilters, workRegions: $workRegions, employmentTypes: $employmentTypes, facilityTypes: $facilityTypes, shifts: $shifts, showClosed: $showClosed)';
}


}

/// @nodoc
abstract mixin class _$JobFilterCopyWith<$Res> implements $JobFilterCopyWith<$Res> {
  factory _$JobFilterCopyWith(_JobFilter value, $Res Function(_JobFilter) _then) = __$JobFilterCopyWithImpl;
@override @useResult
$Res call({
 Set<JobCareerFilter> careerFilters, Set<WorkRegion> workRegions, Set<JobEmploymentType> employmentTypes, Set<FacilityType> facilityTypes, Set<ShiftTime> shifts, bool showClosed
});




}
/// @nodoc
class __$JobFilterCopyWithImpl<$Res>
    implements _$JobFilterCopyWith<$Res> {
  __$JobFilterCopyWithImpl(this._self, this._then);

  final _JobFilter _self;
  final $Res Function(_JobFilter) _then;

/// Create a copy of JobFilter
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? careerFilters = null,Object? workRegions = null,Object? employmentTypes = null,Object? facilityTypes = null,Object? shifts = null,Object? showClosed = null,}) {
  return _then(_JobFilter(
careerFilters: null == careerFilters ? _self._careerFilters : careerFilters // ignore: cast_nullable_to_non_nullable
as Set<JobCareerFilter>,workRegions: null == workRegions ? _self._workRegions : workRegions // ignore: cast_nullable_to_non_nullable
as Set<WorkRegion>,employmentTypes: null == employmentTypes ? _self._employmentTypes : employmentTypes // ignore: cast_nullable_to_non_nullable
as Set<JobEmploymentType>,facilityTypes: null == facilityTypes ? _self._facilityTypes : facilityTypes // ignore: cast_nullable_to_non_nullable
as Set<FacilityType>,shifts: null == shifts ? _self._shifts : shifts // ignore: cast_nullable_to_non_nullable
as Set<ShiftTime>,showClosed: null == showClosed ? _self.showClosed : showClosed // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
