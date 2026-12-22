import 'package:duty_it/app/modules/company/widgets/company_avatar.dart';
import 'package:flutter/material.dart';

/// A company's own color, fading out from the top of the pages about it.
class CompanyWash extends StatelessWidget {
  const CompanyWash({super.key, required this.name, required this.height});

  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tint = CompanyAvatar.colorsOf(
      name,
      dark: Theme.of(context).brightness == Brightness.dark,
    ).background;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint, tint.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
