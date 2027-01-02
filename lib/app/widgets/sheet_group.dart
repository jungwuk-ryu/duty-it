import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// A part of a sheet whose rows run on to its edges, under its name.
class SheetGroup extends StatelessWidget {
  const SheetGroup({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  /// What keeps from the sides of the sheet.
  static const margin = 20.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: margin),
          child: Text(
            title,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
        child,
      ],
    ),
  );
}
