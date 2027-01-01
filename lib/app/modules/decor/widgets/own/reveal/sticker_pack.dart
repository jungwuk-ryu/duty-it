import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/solid_image.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/pack_prints.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What new stickers are packed in.
enum PackKind {
  clear,
  silver,
  stripes,
  kong,
  check;

  /// As the shader knows it.
  double get _film => switch (this) {
    clear => 0,
    silver => 1,
    stripes || kong || check => 2,
  };

  static PackKind? _last;

  /// Another one each time.
  static PackKind next(math.Random random) {
    final others = [...values]..remove(_last);
    return _last = others[random.nextInt(others.length)];
  }
}

/// How a pack is at one moment.
typedef PackMoment = ({
  /// How far across it is torn, and how wide it gapes.
  double torn,
  double open,

  /// How it is held into the light.
  Offset tilt,

  /// How far the sticker in it has come up, in widths.
  double risen,
});

/// Which part of a pack is drawn: what is behind the sticker, what is before
/// it, or the strip that is torn off.
enum PackPiece { back, front, strip }

/// A pack with a new sticker in it. It is measured in its own width.
class StickerPack {
  StickerPack._({
    required this.kind,
    required this.goods,
    required this._shaders,
    required this._film,
    required this._print,
  });

  final PackKind kind;
  final List<ui.FragmentShader> _shaders;
  final ui.Image _film;
  final ui.Image _print;

  /// Where the sticker lies in it.
  final Rect goods;

  bool get _isClear => kind == PackKind.clear;

  double get high => _isClear ? PackPrints.cardHigh + 1.09 : 1.235;

  /// Where it is torn.
  double get tear => _isClear ? PackPrints.cardHigh + .035 : .135;

  static Rect _goodsIn(PackKind kind, NewSticker sticker) {
    final (top, room) = kind == PackKind.clear
        ? (PackPrints.cardHigh + .13, const Size(.72, .84))
        : (.25, const Size(.72, .84));
    final fitted = applyBoxFit(BoxFit.contain, sticker.size, room).destination;
    return Alignment.center.inscribe(
      fitted,
      Offset(.5 - room.width / 2, top) & room,
    );
  }

  static Future<StickerPack> of(
    PackKind kind,
    NewSticker sticker, {
    required String name,
  }) async {
    final program = await ui.FragmentProgram.fromAsset(
      'shaders/sticker_pack.frag',
    );
    final film = openPackPicture(kind == PackKind.clear ? 'clear' : 'pouch');
    const wide = 780;
    final high = kind == PackKind.clear
        ? PackPrints.cardHigh
        : PackPrints.pouchHigh;
    final print = solidImage(wide, (wide * high).round(), (canvas) {
      canvas.scale(wide.toDouble());
      switch (kind) {
        case PackKind.clear:
          PackPrints.card(canvas, name);
        case PackKind.silver:
          PackPrints.label(canvas, name);
        case PackKind.stripes:
          PackPrints.stripes(canvas);
        case PackKind.kong:
          PackPrints.kong(canvas);
        case PackKind.check:
          PackPrints.check(canvas);
      }
    });
    return StickerPack._(
      kind: kind,
      goods: _goodsIn(kind, sticker),
      shaders: [for (final _ in PackPiece.values) program.fragmentShader()],
      film: await film,
      print: await print,
    );
  }

  /// What may be drawn around it, in widths.
  static const _room = .22;

  /// Draws a [piece] with its left top corner at the middle of the canvas.
  void paint(
    Canvas canvas,
    PackPiece piece, {
    required double wide,
    required NewSticker sticker,
    required PackMoment at,
    required Color room,
    required double light,
  }) {
    final seen = goods.shift(Offset(0, -at.risen));
    final shader = _shaders[piece.index];
    final floats = [
      _room,
      _room,
      wide,
      kind._film,
      piece.index.toDouble(),
      at.torn,
      at.open,
      at.tilt.dx,
      at.tilt.dy,
      room.r,
      room.g,
      room.b,
      seen.center.dx,
      seen.center.dy,
      seen.width * NewSticker.spread,
      seen.height * NewSticker.spread,
      light,
    ];
    for (final (index, value) in floats.indexed) {
      shader.setFloat(index, value);
    }
    shader
      ..setImageSampler(0, _film, filterQuality: FilterQuality.low)
      ..setImageSampler(1, sticker.frosted, filterQuality: FilterQuality.low)
      ..setImageSampler(2, _print, filterQuality: FilterQuality.low);
    canvas
      ..save()
      ..translate(-_room * wide, -_room * wide)
      ..drawRect(
        Offset.zero & Size(1 + 2 * _room, high + 2 * _room) * wide,
        Paint()..shader = shader,
      )
      ..restore();
  }

  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
    _film.dispose();
    _print.dispose();
  }
}

/// Opens one of the pictures that packs are made of.
Future<ui.Image> openPackPicture(String name) async {
  final data = await rootBundle.load('assets/decor/pack/$name.webp');
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  return image;
}
