// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_notification.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AppNotification {

 int get id; String get type; bool get isRead;@JsonKey(readValue: _readEvent) Event? get event;@JsonKey(readValue: _readJobPosting) JobPosting? get jobPosting;/// The volunteer program the alarm is about. The server sends these only
/// to apps that ask for them.
@JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false) VolunteerProgram? get volunteerProgram;/// The condition it matched, as the user set it: the keyword, host, event
/// type or company. Alarms from before the server sent it have none.
 String? get subscriptionLabel;/// The server's own words, for a kind the app does not know and for what
/// only the server can tell, such as what changed.
 String? get title; String? get body;/// The page of the app to open, ahead of any posting it is about.
 String? get link; DateTime? get createdAt;
/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppNotificationCopyWith<AppNotification> get copyWith => _$AppNotificationCopyWithImpl<AppNotification>(this as AppNotification, _$identity);

  /// Serializes this AppNotification to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AppNotification;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppNotification&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.isRead, _this.isRead) || other.isRead == _this.isRead)&&(identical(other.event, _this.event) || other.event == _this.event)&&(identical(other.jobPosting, _this.jobPosting) || other.jobPosting == _this.jobPosting)&&(identical(other.volunteerProgram, _this.volunteerProgram) || other.volunteerProgram == _this.volunteerProgram)&&(identical(other.subscriptionLabel, _this.subscriptionLabel) || other.subscriptionLabel == _this.subscriptionLabel)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.body, _this.body) || other.body == _this.body)&&(identical(other.link, _this.link) || other.link == _this.link)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AppNotification;
  return Object.hash(runtimeType,_this.id,_this.type,_this.isRead,_this.event,_this.jobPosting,_this.volunteerProgram,_this.subscriptionLabel,_this.title,_this.body,_this.link,_this.createdAt);
}

@override
String toString() {
  final _this = this as AppNotification;
  return 'AppNotification(id: ${_this.id}, type: ${_this.type}, isRead: ${_this.isRead}, event: ${_this.event}, jobPosting: ${_this.jobPosting}, volunteerProgram: ${_this.volunteerProgram}, subscriptionLabel: ${_this.subscriptionLabel}, title: ${_this.title}, body: ${_this.body}, link: ${_this.link}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $AppNotificationCopyWith<$Res>  {
  factory $AppNotificationCopyWith(AppNotification value, $Res Function(AppNotification) _then) = _$AppNotificationCopyWithImpl;
@useResult
$Res call({
 int id, String type, bool isRead,@JsonKey(readValue: _readEvent) Event? event,@JsonKey(readValue: _readJobPosting) JobPosting? jobPosting,@JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false) VolunteerProgram? volunteerProgram, String? subscriptionLabel, String? title, String? body, String? link, DateTime? createdAt
});


$EventCopyWith<$Res>? get event;$JobPostingCopyWith<$Res>? get jobPosting;

}
/// @nodoc
class _$AppNotificationCopyWithImpl<$Res>
    implements $AppNotificationCopyWith<$Res> {
  _$AppNotificationCopyWithImpl(this._self, this._then);

  final AppNotification _self;
  final $Res Function(AppNotification) _then;

/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? isRead = null,Object? event = freezed,Object? jobPosting = freezed,Object? volunteerProgram = freezed,Object? subscriptionLabel = freezed,Object? title = freezed,Object? body = freezed,Object? link = freezed,Object? createdAt = freezed,}) {
  return _then(AppNotification(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,isRead: null == isRead ? _self.isRead : isRead // ignore: cast_nullable_to_non_nullable
as bool,event: freezed == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as Event?,jobPosting: freezed == jobPosting ? _self.jobPosting : jobPosting // ignore: cast_nullable_to_non_nullable
as JobPosting?,volunteerProgram: freezed == volunteerProgram ? _self.volunteerProgram : volunteerProgram // ignore: cast_nullable_to_non_nullable
as VolunteerProgram?,subscriptionLabel: freezed == subscriptionLabel ? _self.subscriptionLabel : subscriptionLabel // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,body: freezed == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String?,link: freezed == link ? _self.link : link // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}
/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCopyWith<$Res>? get event {
    if (_self.event == null) {
    return null;
  }

  return $EventCopyWith<$Res>(_self.event!, (value) {
    return _then(_self.copyWith(event: value));
  });
}/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$JobPostingCopyWith<$Res>? get jobPosting {
    if (_self.jobPosting == null) {
    return null;
  }

  return $JobPostingCopyWith<$Res>(_self.jobPosting!, (value) {
    return _then(_self.copyWith(jobPosting: value));
  });
}
}


/// Adds pattern-matching-related methods to [AppNotification].
extension AppNotificationPatterns on AppNotification {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppNotification value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppNotification() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppNotification value)  $default,){
final _that = this;
switch (_that) {
case _AppNotification():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppNotification value)?  $default,){
final _that = this;
switch (_that) {
case _AppNotification() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String type,  bool isRead, @JsonKey(readValue: _readEvent)  Event? event, @JsonKey(readValue: _readJobPosting)  JobPosting? jobPosting, @JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false)  VolunteerProgram? volunteerProgram,  String? subscriptionLabel,  String? title,  String? body,  String? link,  DateTime? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppNotification() when $default != null:
return $default(_that.id,_that.type,_that.isRead,_that.event,_that.jobPosting,_that.volunteerProgram,_that.subscriptionLabel,_that.title,_that.body,_that.link,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String type,  bool isRead, @JsonKey(readValue: _readEvent)  Event? event, @JsonKey(readValue: _readJobPosting)  JobPosting? jobPosting, @JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false)  VolunteerProgram? volunteerProgram,  String? subscriptionLabel,  String? title,  String? body,  String? link,  DateTime? createdAt)  $default,) {final _that = this;
switch (_that) {
case _AppNotification():
return $default(_that.id,_that.type,_that.isRead,_that.event,_that.jobPosting,_that.volunteerProgram,_that.subscriptionLabel,_that.title,_that.body,_that.link,_that.createdAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String type,  bool isRead, @JsonKey(readValue: _readEvent)  Event? event, @JsonKey(readValue: _readJobPosting)  JobPosting? jobPosting, @JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false)  VolunteerProgram? volunteerProgram,  String? subscriptionLabel,  String? title,  String? body,  String? link,  DateTime? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _AppNotification() when $default != null:
return $default(_that.id,_that.type,_that.isRead,_that.event,_that.jobPosting,_that.volunteerProgram,_that.subscriptionLabel,_that.title,_that.body,_that.link,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AppNotification implements AppNotification {
  const _AppNotification({required this.id, required this.type, required this.isRead, @JsonKey(readValue: _readEvent) this.event, @JsonKey(readValue: _readJobPosting) this.jobPosting, @JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false) this.volunteerProgram, this.subscriptionLabel, this.title, this.body, this.link, this.createdAt});
  factory _AppNotification.fromJson(Map<String, dynamic> json) => _$AppNotificationFromJson(json);

@override final  int id;
@override final  String type;
@override final  bool isRead;
@override@JsonKey(readValue: _readEvent) final  Event? event;
@override@JsonKey(readValue: _readJobPosting) final  JobPosting? jobPosting;
/// The volunteer program the alarm is about. The server sends these only
/// to apps that ask for them.
@override@JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false) final  VolunteerProgram? volunteerProgram;
/// The condition it matched, as the user set it: the keyword, host, event
/// type or company. Alarms from before the server sent it have none.
@override final  String? subscriptionLabel;
/// The server's own words, for a kind the app does not know and for what
/// only the server can tell, such as what changed.
@override final  String? title;
@override final  String? body;
/// The page of the app to open, ahead of any posting it is about.
@override final  String? link;
@override final  DateTime? createdAt;

/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppNotificationCopyWith<_AppNotification> get copyWith => __$AppNotificationCopyWithImpl<_AppNotification>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AppNotificationToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppNotification&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.isRead, isRead) || other.isRead == isRead)&&(identical(other.event, event) || other.event == event)&&(identical(other.jobPosting, jobPosting) || other.jobPosting == jobPosting)&&(identical(other.volunteerProgram, volunteerProgram) || other.volunteerProgram == volunteerProgram)&&(identical(other.subscriptionLabel, subscriptionLabel) || other.subscriptionLabel == subscriptionLabel)&&(identical(other.title, title) || other.title == title)&&(identical(other.body, body) || other.body == body)&&(identical(other.link, link) || other.link == link)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,type,isRead,event,jobPosting,volunteerProgram,subscriptionLabel,title,body,link,createdAt);
}

@override
String toString() {
    return 'AppNotification(id: $id, type: $type, isRead: $isRead, event: $event, jobPosting: $jobPosting, volunteerProgram: $volunteerProgram, subscriptionLabel: $subscriptionLabel, title: $title, body: $body, link: $link, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$AppNotificationCopyWith<$Res> implements $AppNotificationCopyWith<$Res> {
  factory _$AppNotificationCopyWith(_AppNotification value, $Res Function(_AppNotification) _then) = __$AppNotificationCopyWithImpl;
@override @useResult
$Res call({
 int id, String type, bool isRead,@JsonKey(readValue: _readEvent) Event? event,@JsonKey(readValue: _readJobPosting) JobPosting? jobPosting,@JsonKey(readValue: _readVolunteerProgram, fromJson: _volunteerProgramFromJson, includeToJson: false) VolunteerProgram? volunteerProgram, String? subscriptionLabel, String? title, String? body, String? link, DateTime? createdAt
});


@override $EventCopyWith<$Res>? get event;@override $JobPostingCopyWith<$Res>? get jobPosting;

}
/// @nodoc
class __$AppNotificationCopyWithImpl<$Res>
    implements _$AppNotificationCopyWith<$Res> {
  __$AppNotificationCopyWithImpl(this._self, this._then);

  final _AppNotification _self;
  final $Res Function(_AppNotification) _then;

/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? isRead = null,Object? event = freezed,Object? jobPosting = freezed,Object? volunteerProgram = freezed,Object? subscriptionLabel = freezed,Object? title = freezed,Object? body = freezed,Object? link = freezed,Object? createdAt = freezed,}) {
  return _then(_AppNotification(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,isRead: null == isRead ? _self.isRead : isRead // ignore: cast_nullable_to_non_nullable
as bool,event: freezed == event ? _self.event : event // ignore: cast_nullable_to_non_nullable
as Event?,jobPosting: freezed == jobPosting ? _self.jobPosting : jobPosting // ignore: cast_nullable_to_non_nullable
as JobPosting?,volunteerProgram: freezed == volunteerProgram ? _self.volunteerProgram : volunteerProgram // ignore: cast_nullable_to_non_nullable
as VolunteerProgram?,subscriptionLabel: freezed == subscriptionLabel ? _self.subscriptionLabel : subscriptionLabel // ignore: cast_nullable_to_non_nullable
as String?,title: freezed == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String?,body: freezed == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String?,link: freezed == link ? _self.link : link // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EventCopyWith<$Res>? get event {
    if (_self.event == null) {
    return null;
  }

  return $EventCopyWith<$Res>(_self.event!, (value) {
    return _then(_self.copyWith(event: value));
  });
}/// Create a copy of AppNotification
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$JobPostingCopyWith<$Res>? get jobPosting {
    if (_self.jobPosting == null) {
    return null;
  }

  return $JobPostingCopyWith<$Res>(_self.jobPosting!, (value) {
    return _then(_self.copyWith(jobPosting: value));
  });
}
}

// dart format on
