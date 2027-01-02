import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// What a picture that goes to others is about, and the app it is from.
class PictureHead extends StatelessWidget {
  const PictureHead(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.text,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
              height: 1.3,
            ),
          ),
        ),
        Row(
          spacing: 5,
          children: [
            Image.asset(Assets.icons.logo.path, width: 17, height: 17),
            Text(
              '듀잇',
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
