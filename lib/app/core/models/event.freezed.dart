// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'event.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Event {

 int get id; String get title;@JsonKey(fromJson: parseEventTimestamp) DateTime? get startAt;@JsonKey(fromJson: parseEventTimestamp) DateTime? get endAt;@JsonKey(fromJson: parseEventTimestamp) DateTime? get recruitmentStartAt;@JsonKey(fromJson: parseEventTimestamp) DateTime? get recruitmentEndAt; String get uri; String get thumbnail;/// The code of the event's type in the server's list
/// (EventTypeCatalogService). A server without the list sends only
/// `eventType`, one of the built-in types.
@JsonKey(readValue: _readEventTypeCode) String get eventTypeCode;/// The type's name as the server sends it with the event.
@JsonKey(readValue: _readEventTypeName) String? get eventTypeName;/// The built-in type the server shows older app versions for this type
/// (`eventType`), which its `types` filter also matches. Siri's fixed
/// list of types uses it for a type that list does not have.
@JsonKey(name: 'eventType', readValue: _readLegacyEventType) String? get legacyEventType; Host get host; bool get isBookmarked;
/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EventCopyWith<Event> get copyWith => _$EventCopyWithImpl<Event>(this as Event, _$identity);

  /// Serializes this Event to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Event;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Event&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.startAt, _this.startAt) || other.startAt == _this.startAt)&&(identical(other.endAt, _this.endAt) || other.endAt == _this.endAt)&&(identical(other.recruitmentStartAt, _this.recruitmentStartAt) || other.recruitmentStartAt == _this.recruitmentStartAt)&&(identical(other.recruitmentEndAt, _this.recruitmentEndAt) || other.recruitmentEndAt == _this.recruitmentEndAt)&&(identical(other.uri, _this.uri) || other.uri == _this.uri)&&(identical(other.thumbnail, _this.thumbnail) || other.thumbnail == _this.thumbnail)&&(identical(other.eventTypeCode, _this.eventTypeCode) || other.eventTypeCode == _this.eventTypeCode)&&(identical(other.eventTypeName, _this.eventTypeName) || other.eventTypeName == _this.eventTypeName)&&(identical(other.legacyEventType, _this.legacyEventType) || other.legacyEventType == _this.legacyEventType)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.isBookmarked, _this.isBookmarked) || other.isBookmarked == _this.isBookmarked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Event;
  return Object.hash(runtimeType,_this.id,_this.title,_this.startAt,_this.endAt,_this.recruitmentStartAt,_this.recruitmentEndAt,_this.uri,_this.thumbnail,_this.eventTypeCode,_this.eventTypeName,_this.legacyEventType,_this.host,_this.isBookmarked);
}

@override
String toString() {
  final _this = this as Event;
  return 'Event(id: ${_this.id}, title: ${_this.title}, startAt: ${_this.startAt}, endAt: ${_this.endAt}, recruitmentStartAt: ${_this.recruitmentStartAt}, recruitmentEndAt: ${_this.recruitmentEndAt}, uri: ${_this.uri}, thumbnail: ${_this.thumbnail}, eventTypeCode: ${_this.eventTypeCode}, eventTypeName: ${_this.eventTypeName}, legacyEventType: ${_this.legacyEventType}, host: ${_this.host}, isBookmarked: ${_this.isBookmarked})';
}


}

/// @nodoc
abstract mixin class $EventCopyWith<$Res>  {
  factory $EventCopyWith(Event value, $Res Function(Event) _then) = _$EventCopyWithImpl;
@useResult
$Res call({
 int id, String title,@JsonKey(fromJson: parseEventTimestamp) DateTime? startAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? endAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentStartAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentEndAt, String uri, String thumbnail,@JsonKey(readValue: _readEventTypeCode) String eventTypeCode,@JsonKey(readValue: _readEventTypeName) String? eventTypeName,@JsonKey(name: 'eventType', readValue: _readLegacyEventType) String? legacyEventType, Host host, bool isBookmarked
});


$HostCopyWith<$Res> get host;

}
/// @nodoc
class _$EventCopyWithImpl<$Res>
    implements $EventCopyWith<$Res> {
  _$EventCopyWithImpl(this._self, this._then);

  final Event _self;
  final $Res Function(Event) _then;

/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? title = null,Object? startAt = freezed,Object? endAt = freezed,Object? recruitmentStartAt = freezed,Object? recruitmentEndAt = freezed,Object? uri = null,Object? thumbnail = null,Object? eventTypeCode = null,Object? eventTypeName = freezed,Object? legacyEventType = freezed,Object? host = null,Object? isBookmarked = null,}) {
  return _then(Event(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,startAt: freezed == startAt ? _self.startAt : startAt // ignore: cast_nullable_to_non_nullable
as DateTime?,endAt: freezed == endAt ? _self.endAt : endAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentStartAt: freezed == recruitmentStartAt ? _self.recruitmentStartAt : recruitmentStartAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentEndAt: freezed == recruitmentEndAt ? _self.recruitmentEndAt : recruitmentEndAt // ignore: cast_nullable_to_non_nullable
as DateTime?,uri: null == uri ? _self.uri : uri // ignore: cast_nullable_to_non_nullable
as String,thumbnail: null == thumbnail ? _self.thumbnail : thumbnail // ignore: cast_nullable_to_non_nullable
as String,eventTypeCode: null == eventTypeCode ? _self.eventTypeCode : eventTypeCode // ignore: cast_nullable_to_non_nullable
as String,eventTypeName: freezed == eventTypeName ? _self.eventTypeName : eventTypeName // ignore: cast_nullable_to_non_nullable
as String?,legacyEventType: freezed == legacyEventType ? _self.legacyEventType : legacyEventType // ignore: cast_nullable_to_non_nullable
as String?,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as Host,isBookmarked: null == isBookmarked ? _self.isBookmarked : isBookmarked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HostCopyWith<$Res> get host {
  
  return $HostCopyWith<$Res>(_self.host, (value) {
    return _then(_self.copyWith(host: value));
  });
}
}


/// Adds pattern-matching-related methods to [Event].
extension EventPatterns on Event {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Event value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Event() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Event value)  $default,){
final _that = this;
switch (_that) {
case _Event():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Event value)?  $default,){
final _that = this;
switch (_that) {
case _Event() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String title, @JsonKey(fromJson: parseEventTimestamp)  DateTime? startAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? endAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentStartAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentEndAt,  String uri,  String thumbnail, @JsonKey(readValue: _readEventTypeCode)  String eventTypeCode, @JsonKey(readValue: _readEventTypeName)  String? eventTypeName, @JsonKey(name: 'eventType', readValue: _readLegacyEventType)  String? legacyEventType,  Host host,  bool isBookmarked)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Event() when $default != null:
return $default(_that.id,_that.title,_that.startAt,_that.endAt,_that.recruitmentStartAt,_that.recruitmentEndAt,_that.uri,_that.thumbnail,_that.eventTypeCode,_that.eventTypeName,_that.legacyEventType,_that.host,_that.isBookmarked);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String title, @JsonKey(fromJson: parseEventTimestamp)  DateTime? startAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? endAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentStartAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentEndAt,  String uri,  String thumbnail, @JsonKey(readValue: _readEventTypeCode)  String eventTypeCode, @JsonKey(readValue: _readEventTypeName)  String? eventTypeName, @JsonKey(name: 'eventType', readValue: _readLegacyEventType)  String? legacyEventType,  Host host,  bool isBookmarked)  $default,) {final _that = this;
switch (_that) {
case _Event():
return $default(_that.id,_that.title,_that.startAt,_that.endAt,_that.recruitmentStartAt,_that.recruitmentEndAt,_that.uri,_that.thumbnail,_that.eventTypeCode,_that.eventTypeName,_that.legacyEventType,_that.host,_that.isBookmarked);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String title, @JsonKey(fromJson: parseEventTimestamp)  DateTime? startAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? endAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentStartAt, @JsonKey(fromJson: parseEventTimestamp)  DateTime? recruitmentEndAt,  String uri,  String thumbnail, @JsonKey(readValue: _readEventTypeCode)  String eventTypeCode, @JsonKey(readValue: _readEventTypeName)  String? eventTypeName, @JsonKey(name: 'eventType', readValue: _readLegacyEventType)  String? legacyEventType,  Host host,  bool isBookmarked)?  $default,) {final _that = this;
switch (_that) {
case _Event() when $default != null:
return $default(_that.id,_that.title,_that.startAt,_that.endAt,_that.recruitmentStartAt,_that.recruitmentEndAt,_that.uri,_that.thumbnail,_that.eventTypeCode,_that.eventTypeName,_that.legacyEventType,_that.host,_that.isBookmarked);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Event implements Event {
  const _Event({required this.id, this.title = "?", @JsonKey(fromJson: parseEventTimestamp) this.startAt, @JsonKey(fromJson: parseEventTimestamp) this.endAt, @JsonKey(fromJson: parseEventTimestamp) this.recruitmentStartAt, @JsonKey(fromJson: parseEventTimestamp) this.recruitmentEndAt, this.uri = "", this.thumbnail = "", @JsonKey(readValue: _readEventTypeCode) this.eventTypeCode = 'ETC', @JsonKey(readValue: _readEventTypeName) this.eventTypeName, @JsonKey(name: 'eventType', readValue: _readLegacyEventType) this.legacyEventType, this.host = const Host(id: 0), this.isBookmarked = false});
  factory _Event.fromJson(Map<String, dynamic> json) => _$EventFromJson(json);

@override final  int id;
@override@JsonKey() final  String title;
@override@JsonKey(fromJson: parseEventTimestamp) final  DateTime? startAt;
@override@JsonKey(fromJson: parseEventTimestamp) final  DateTime? endAt;
@override@JsonKey(fromJson: parseEventTimestamp) final  DateTime? recruitmentStartAt;
@override@JsonKey(fromJson: parseEventTimestamp) final  DateTime? recruitmentEndAt;
@override@JsonKey() final  String uri;
@override@JsonKey() final  String thumbnail;
/// The code of the event's type in the server's list
/// (EventTypeCatalogService). A server without the list sends only
/// `eventType`, one of the built-in types.
@override@JsonKey(readValue: _readEventTypeCode) final  String eventTypeCode;
/// The type's name as the server sends it with the event.
@override@JsonKey(readValue: _readEventTypeName) final  String? eventTypeName;
/// The built-in type the server shows older app versions for this type
/// (`eventType`), which its `types` filter also matches. Siri's fixed
/// list of types uses it for a type that list does not have.
@override@JsonKey(name: 'eventType', readValue: _readLegacyEventType) final  String? legacyEventType;
@override@JsonKey() final  Host host;
@override@JsonKey() final  bool isBookmarked;

/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EventCopyWith<_Event> get copyWith => __$EventCopyWithImpl<_Event>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Event&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&(identical(other.startAt, startAt) || other.startAt == startAt)&&(identical(other.endAt, endAt) || other.endAt == endAt)&&(identical(other.recruitmentStartAt, recruitmentStartAt) || other.recruitmentStartAt == recruitmentStartAt)&&(identical(other.recruitmentEndAt, recruitmentEndAt) || other.recruitmentEndAt == recruitmentEndAt)&&(identical(other.uri, uri) || other.uri == uri)&&(identical(other.thumbnail, thumbnail) || other.thumbnail == thumbnail)&&(identical(other.eventTypeCode, eventTypeCode) || other.eventTypeCode == eventTypeCode)&&(identical(other.eventTypeName, eventTypeName) || other.eventTypeName == eventTypeName)&&(identical(other.legacyEventType, legacyEventType) || other.legacyEventType == legacyEventType)&&(identical(other.host, host) || other.host == host)&&(identical(other.isBookmarked, isBookmarked) || other.isBookmarked == isBookmarked));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,title,startAt,endAt,recruitmentStartAt,recruitmentEndAt,uri,thumbnail,eventTypeCode,eventTypeName,legacyEventType,host,isBookmarked);
}

@override
String toString() {
    return 'Event(id: $id, title: $title, startAt: $startAt, endAt: $endAt, recruitmentStartAt: $recruitmentStartAt, recruitmentEndAt: $recruitmentEndAt, uri: $uri, thumbnail: $thumbnail, eventTypeCode: $eventTypeCode, eventTypeName: $eventTypeName, legacyEventType: $legacyEventType, host: $host, isBookmarked: $isBookmarked)';
}


}

/// @nodoc
abstract mixin class _$EventCopyWith<$Res> implements $EventCopyWith<$Res> {
  factory _$EventCopyWith(_Event value, $Res Function(_Event) _then) = __$EventCopyWithImpl;
@override @useResult
$Res call({
 int id, String title,@JsonKey(fromJson: parseEventTimestamp) DateTime? startAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? endAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentStartAt,@JsonKey(fromJson: parseEventTimestamp) DateTime? recruitmentEndAt, String uri, String thumbnail,@JsonKey(readValue: _readEventTypeCode) String eventTypeCode,@JsonKey(readValue: _readEventTypeName) String? eventTypeName,@JsonKey(name: 'eventType', readValue: _readLegacyEventType) String? legacyEventType, Host host, bool isBookmarked
});


@override $HostCopyWith<$Res> get host;

}
/// @nodoc
class __$EventCopyWithImpl<$Res>
    implements _$EventCopyWith<$Res> {
  __$EventCopyWithImpl(this._self, this._then);

  final _Event _self;
  final $Res Function(_Event) _then;

/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = null,Object? startAt = freezed,Object? endAt = freezed,Object? recruitmentStartAt = freezed,Object? recruitmentEndAt = freezed,Object? uri = null,Object? thumbnail = null,Object? eventTypeCode = null,Object? eventTypeName = freezed,Object? legacyEventType = freezed,Object? host = null,Object? isBookmarked = null,}) {
  return _then(_Event(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,startAt: freezed == startAt ? _self.startAt : startAt // ignore: cast_nullable_to_non_nullable
as DateTime?,endAt: freezed == endAt ? _self.endAt : endAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentStartAt: freezed == recruitmentStartAt ? _self.recruitmentStartAt : recruitmentStartAt // ignore: cast_nullable_to_non_nullable
as DateTime?,recruitmentEndAt: freezed == recruitmentEndAt ? _self.recruitmentEndAt : recruitmentEndAt // ignore: cast_nullable_to_non_nullable
as DateTime?,uri: null == uri ? _self.uri : uri // ignore: cast_nullable_to_non_nullable
as String,thumbnail: null == thumbnail ? _self.thumbnail : thumbnail // ignore: cast_nullable_to_non_nullable
as String,eventTypeCode: null == eventTypeCode ? _self.eventTypeCode : eventTypeCode // ignore: cast_nullable_to_non_nullable
as String,eventTypeName: freezed == eventTypeName ? _self.eventTypeName : eventTypeName // ignore: cast_nullable_to_non_nullable
as String?,legacyEventType: freezed == legacyEventType ? _self.legacyEventType : legacyEventType // ignore: cast_nullable_to_non_nullable
as String?,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as Host,isBookmarked: null == isBookmarked ? _self.isBookmarked : isBookmarked // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of Event
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$HostCopyWith<$Res> get host {
  
  return $HostCopyWith<$Res>(_self.host, (value) {
    return _then(_self.copyWith(host: value));
  });
}
}

// dart format on
