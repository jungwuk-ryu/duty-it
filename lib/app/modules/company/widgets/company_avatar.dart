import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:flutter/material.dart';

/// A company's mark: the first letter of its name on a soft color of its
/// own, the same everywhere the company shows, as companies have no logos
/// in the data.
class CompanyAvatar extends StatelessWidget {
  const CompanyAvatar({super.key, required this.name, this.size = 48});

  final String name;
  final double size;

  /// Hues that read well behind a letter in both themes.
  static const _hues = <double>[4, 24, 42, 145, 172, 200, 222, 258, 286, 330];

  /// The company's own soft color, and the deeper one its letter is in.
  static ({Color background, Color foreground}) colorsOf(
    String name, {
    required bool dark,
  }) {
    final hue = _hues[_hash(CompanyText.plainName(name)) % _hues.length];
    return (
      background: dark
          ? HSLColor.fromAHSL(1, hue, .32, .24).toColor()
          : HSLColor.fromAHSL(1, hue, .78, .94).toColor(),
      foreground: dark
          ? HSLColor.fromAHSL(1, hue, .80, .80).toColor()
          : HSLColor.fromAHSL(1, hue, .58, .40).toColor(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (:background, :foreground) = colorsOf(
      name,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * .3),
          border: Border.all(color: foreground.withValues(alpha: .12)),
        ),
        child: Text(
          CompanyText.initial(name),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: foreground,
            fontSize: size * .42,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }

  /// A hash that stays the same across runs, unlike [String.hashCode].
  static int _hash(String text) {
    var hash = 0;
    for (final unit in text.codeUnits) {
      hash = (hash * 31 + unit) & 0x3fffffff;
    }
    return hash;
  }
}
