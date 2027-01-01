import 'dart:math';

import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A text on its way to somebody without the password: one letter after the
/// other turns into two that say nothing.
class LockingText extends StatelessWidget {
  const LockingText(
    this.text, {
    super.key,
    required this.share,
    required this.style,
    required this.lockedColor,
    this.maxLines,
  });

  final String text;

  /// How much of it is locked, from none to 1 for all of it.
  final double share;

  /// What can still be read. The rest has the [lockedColor].
  final TextStyle style;
  final Color lockedColor;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final words = _wordsOf(text);
    final locked = TextStyle(
      color: lockedColor,
      fontSize: switch (style.fontSize) {
        final size? => size * .86,
        null => null,
      },
    );
    return ExcludeSemantics(
      child: TweenAnimationBuilder(
        tween: Tween(end: share),
        duration: DuoMotion.durationOf(context),
        builder: (context, share, _) => Text.rich(
          TextSpan(
            children: [
              for (final (index, word) in words.indexed) ...[
                if (index > 0) const TextSpan(text: ' '),
                for (final (place, letter) in word.indexed)
                  TextSpan(
                    text:
                        '${place > 0 && word.length <= _mostTogether ? '\u2060' : ''}'
                        '${letter.turn < share ? letter.locked : letter.plain}',
                    style: letter.turn < share ? locked : null,
                  ),
              ],
            ],
          ),
          style: style,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.clip,
        ),
      ),
    );
  }

  /// A longer word may go on in the next line.
  static const _mostTogether = 8;

  static const _letters =
      'ABCDEFGHJKMNPQRSTVWXYZabcdefghjkmnpqrstvwxyz23456789';

  /// The words of [text], and when it is the turn of each letter. The same text
  /// is always locked the same way, or it would flicker while somebody types.
  static List<List<({String plain, String locked, double turn})>> _wordsOf(
    String text,
  ) {
    final seed = text.runes.fold(17, (sum, it) => sum * 31 + it);
    final random = Random(seed);
    String any() => _letters[random.nextInt(_letters.length)];
    final words = [
      for (final word in text.split(RegExp(r'\s+')))
        if (word.isNotEmpty) [...word.characters],
    ];
    final count = words.fold(0, (sum, word) => sum + word.length);
    final turns = [for (var i = 0; i < count; i++) i / count]..shuffle(random);
    var next = 0;
    return [
      for (final word in words)
        [
          for (final letter in word)
            (plain: letter, locked: any() + any(), turn: turns[next++]),
        ],
    ];
  }
}
