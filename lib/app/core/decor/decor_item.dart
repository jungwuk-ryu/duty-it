import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:flutter/foundation.dart';

/// The boxes the items come in.
enum DecorPack {
  /// Made of one's own photos.
  own('내 스티커', '내 스티커'),
  basic('콩이 기본', '콩이 기본'),
  winter('겨울 스티커', '겨울'),
  nursing('간호 생활', '간호 생활');

  const DecorPack(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// What a living item is up to on the day it stands on.
enum ItemPose {
  /// Coffee in hand, for an early start.
  day('before'),
  evening('eve'),
  night('night'),

  /// Asleep under a blanket.
  sleep('rest'),
  free('free'),
  trip('trip'),

  /// Glasses on, over a book.
  study('edu'),

  /// Phone in hand.
  call('work');

  const ItemPose(this.code);

  /// As its pictures are named.
  final String code;
}

/// The size of a picture and the place it stands on.
@immutable
class DecorShape {
  const DecorShape(this.width, this.height, this.footX, this.footWidth);

  /// For one made of a photo, before its picture is here.
  static const unknown = DecorShape(1.6, 1.6, .5, .6);

  /// In units that are the same for all items, so that they keep their sizes
  /// beside each other.
  final double width;
  final double height;

  /// The middle of where it touches the ground, and how wide that is, as parts
  /// of the picture's width.
  final double footX;
  final double footWidth;
}

/// A picture of somebody's own, and how it would stand on a day. By night it
/// keeps its colours: whoever made it of a photo knows what they are.
typedef OwnPicture = ({ui.Image image, DecorShape shape});

/// Something small to stand on a day of the calendar.
@immutable
sealed class DecorItem {
  const DecorItem(this.id, this.name);

  /// As the account knows it.
  final String id;
  final String name;

  DecorPack get pack;
  DecorShape shape(ItemPose pose);

  static PackItem? byId(String? id) => _byId[id];
  static final _byId = {for (final item in all) item.id: item};

  static List<PackItem> of(DecorPack pack) => [
    for (final item in all)
      if (item.pack == pack) item,
  ];

  static const kong = PackItem._living('kong', '콩이', DecorPack.basic, {
    ItemPose.day: DecorShape(1.726, 1.684, .498, .466),
    ItemPose.evening: DecorShape(1.726, 1.746, .498, .446),
    ItemPose.night: DecorShape(1.719, 1.746, .502, .452),
    ItemPose.sleep: DecorShape(2.062, .99, .547, .8),
    ItemPose.free: DecorShape(1.801, 1.898, .5, .45),
    ItemPose.trip: DecorShape(1.726, 1.684, .498, .59),
    ItemPose.study: DecorShape(1.726, 1.684, .498, .637),
    ItemPose.call: DecorShape(1.726, 1.684, .498, .466),
  });
  static const heart = PackItem._(
    'heart',
    '하트',
    DecorPack.basic,
    DecorShape(1.746, 1.464, .5, .213),
  );
  static const star = PackItem._(
    'star',
    '별',
    DecorPack.basic,
    DecorShape(1.774, 1.664, .5, .651),
  );
  static const moon = PackItem._(
    'zz',
    '꿀잠 달',
    DecorPack.basic,
    DecorShape(1.774, 1.877, .459, .864),
  );
  static const coffee = PackItem._(
    'coffee',
    '커피',
    DecorPack.basic,
    DecorShape(1.251, 1.987, .5, .72),
  );
  static const bag = PackItem._(
    'bag',
    '여행 가방',
    DecorPack.basic,
    DecorShape(1.244, 1.822, .514, .812),
  );
  static const gift = PackItem._(
    'gift',
    '선물',
    DecorPack.basic,
    DecorShape(1.671, 1.774, .499, .685),
  );
  static const cake = PackItem._(
    'cake',
    '케이크',
    DecorPack.basic,
    DecorShape(1.513, 1.843, .505, .832),
  );
  static const party = PackItem._(
    'party',
    '폭죽',
    DecorPack.basic,
    DecorShape(1.629, 1.781, .136, .268),
  );
  static const book = PackItem._(
    'book',
    '책',
    DecorPack.basic,
    DecorShape(1.574, 1.767, .488, .967),
  );
  static const tooth = PackItem._(
    'tooth',
    '치아',
    DecorPack.basic,
    DecorShape(1.746, 1.808, .393, .545),
  );
  static const piggyBank = PackItem._(
    'won',
    '돼지 저금통',
    DecorPack.basic,
    DecorShape(1.293, 1.829, .484, .676),
  );

  static const santa = PackItem._living('santa', '산타 콩이', DecorPack.winter, {
    ItemPose.day: DecorShape(1.726, 2.021, .498, .47),
    ItemPose.evening: DecorShape(1.726, 2.083, .497, .456),
    ItemPose.night: DecorShape(1.719, 2.083, .503, .462),
    ItemPose.sleep: DecorShape(2.062, 1.244, .49, .943),
    ItemPose.free: DecorShape(1.801, 2.021, .5, .45),
    ItemPose.trip: DecorShape(1.726, 2.021, .498, .614),
    ItemPose.study: DecorShape(1.726, 2.021, .498, .637),
    ItemPose.call: DecorShape(1.726, 2.021, .498, .47),
  });
  static const tree = PackItem._(
    'tree',
    '트리',
    DecorPack.winter,
    DecorShape(1.478, 1.953, .498, .847),
  );
  static const snowman = PackItem._(
    'snowman',
    '눈사람',
    DecorPack.winter,
    DecorShape(1.746, 1.87, .5, .469),
  );
  static const mitten = PackItem._(
    'mitten',
    '손모아장갑',
    DecorPack.winter,
    DecorShape(1.258, 1.678, .422, .779),
  );
  static const cocoa = PackItem._(
    'cocoa',
    '코코아',
    DecorPack.winter,
    DecorShape(1.499, 1.801, .392, .683),
  );
  static const flake = PackItem._(
    'flake',
    '눈송이',
    DecorPack.winter,
    DecorShape(1.513, 1.664, .5, .259),
  );
  static const bell = PackItem._(
    'bell',
    '종',
    DecorPack.winter,
    DecorShape(1.389, 1.691, .5, .807),
  );
  static const sunrise = PackItem._(
    'sunup',
    '해돋이',
    DecorPack.winter,
    DecorShape(1.829, 1.602, .5, .992),
  );

  static const stethoscope = PackItem._(
    'scope',
    '청진기',
    DecorPack.nursing,
    DecorShape(1.375, 1.849, .412, .655),
  );
  static const drip = PackItem._(
    'iv',
    '수액',
    DecorPack.nursing,
    DecorShape(1.045, 1.801, .5, .592),
  );
  static const band = PackItem._(
    'band',
    '밴드',
    DecorPack.nursing,
    DecorShape(1.643, 1.451, .207, .326),
  );
  static const chart = PackItem._(
    'clip',
    '차트',
    DecorPack.nursing,
    DecorShape(1.238, 1.746, .486, .928),
  );
  static const pen = PackItem._(
    'pen3',
    '삼색 펜',
    DecorPack.nursing,
    DecorShape(.811, 1.664, .235, .292),
  );
  static const vitamins = PackItem._(
    'vita',
    '비타민',
    DecorPack.nursing,
    DecorShape(1.657, 1.526, .488, .95),
  );
  static const donut = PackItem._(
    'donut',
    '도넛',
    DecorPack.nursing,
    DecorShape(1.581, 1.664, .503, .554),
  );
  static const home = PackItem._(
    'home',
    '집',
    DecorPack.nursing,
    DecorShape(1.753, 1.774, .486, .651),
  );

  static const all = [
    kong,
    heart,
    star,
    moon,
    coffee,
    bag,
    gift,
    cake,
    party,
    book,
    tooth,
    piggyBank,
    santa,
    tree,
    snowman,
    mitten,
    cocoa,
    flake,
    bell,
    sunrise,
    stethoscope,
    drip,
    band,
    chart,
    pen,
    vitamins,
    donut,
    home,
  ];

  /// Not for a day: what lies on the diary while nobody can read it, and once
  /// it is open.
  static const lock = PackItem._(
    'lock',
    '자물쇠',
    DecorPack.basic,
    DecorShape(1.21, 1.499, .5, .932),
  );
  static const openLock = PackItem._(
    'unlock',
    '열린 자물쇠',
    DecorPack.basic,
    DecorShape(1.21, 1.733, .5, .949),
  );
}

/// One that comes with the app.
class PackItem extends DecorItem {
  const PackItem._(super.id, super.name, this.pack, this._shape)
    : _poses = const {};

  const PackItem._living(super.id, super.name, this.pack, this._poses)
    : _shape = null;

  @override
  final DecorPack pack;
  final DecorShape? _shape;
  final Map<ItemPose, DecorShape> _poses;

  /// Whether it follows what the day brings.
  bool get isLiving => _poses.isNotEmpty;

  @override
  DecorShape shape(ItemPose pose) => _shape ?? _poses[pose]!;

  /// The picture of it, in the light of the day or of the night.
  String picture(ItemPose pose, {required bool isNight}) {
    final name = isLiving ? '$id-${pose.code}' : id;
    return 'assets/decor/items/${name}_${isNight ? 'night' : 'day'}.webp';
  }
}

/// One that somebody made of a photo.
class OwnItem extends DecorItem {
  const OwnItem({
    required String id,
    required String name,
    required this.look,
    required this.image,
    required this.madeAt,
    this.picture,
  }) : super(id, name);

  /// Reads a record. Null where it names no picture.
  static OwnItem? fromValue(
    String id,
    Map<String, dynamic> value, {
    required OwnPicture? Function(String image) pictureOf,
  }) => switch (value['image']) {
    final String image => OwnItem(
      id: id,
      name: switch (value['name']) {
        final String name when name.isNotEmpty => name,
        _ => nameless,
      },
      look: OwnLook.fromCode(value['look']),
      image: image,
      madeAt: value['madeAt'] as int? ?? 0,
      picture: pictureOf(image),
    ),
    _ => null,
  };

  static const nameless = '내 스티커';
  static const maxName = 12;

  /// Null for one of a later version of the app.
  final OwnLook? look;

  /// The hash of the picture.
  final String image;

  /// In milliseconds since 1970. It is what the account orders them by, so one
  /// that was put elsewhere has the time of the place it stands in.
  final int madeAt;

  /// Null until it is on this phone. The item is not to be seen before.
  final OwnPicture? picture;

  @override
  DecorPack get pack => DecorPack.own;

  @override
  DecorShape shape(ItemPose pose) => picture?.shape ?? DecorShape.unknown;

  Map<String, dynamic> toValue() => {
    'name': name,
    'look': look?.code,
    'image': image,
    'madeAt': madeAt,
  };

  @override
  bool operator ==(Object other) =>
      other is OwnItem &&
      other.id == id &&
      other.name == name &&
      other.look == look &&
      other.image == image &&
      other.madeAt == madeAt &&
      other.picture == picture;

  @override
  int get hashCode => Object.hash(id, name, look, image, madeAt, picture);
}
