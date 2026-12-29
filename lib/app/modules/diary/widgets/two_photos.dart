import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:flutter/material.dart';

/// The two photos of a day on which two devices each put one. A page has room
/// for one, and only the person knows which.
class TwoPhotos extends StatelessWidget {
  const TwoPhotos({
    super.key,
    required this.mine,
    required this.theirs,
    required this.onChosen,
  });

  /// The one from this device. Null until it can be shown, as is the other.
  final Widget? mine;
  final Widget? theirs;
  final void Function({required bool isMine}) onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const TrayNote('두 기기에서 넣은 사진이 달라요. 남길 사진을 골라 주세요'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          for (final (label, picture, isMine) in [
            ('이 기기의 사진', mine, true),
            ('다른 기기의 사진', theirs, false),
          ])
            Expanded(
              child: _Photo(
                label,
                picture: picture,
                onTap: () => onChosen(isMine: isMine),
              ),
            ),
        ],
      ),
    ],
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.label, {required this.picture, required this.onTap});

  final String label;
  final Widget? picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label 남기기',
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      onTap: onTap,
      child: Column(
        spacing: 6,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: context.colors.mutedSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child:
                  picture ??
                  Icon(Icons.image_outlined, color: context.colors.icon),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
  );
}
