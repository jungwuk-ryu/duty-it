import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/decor/controllers/small_photo_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/developing_photo.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/warning_card.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The photo that goes with something, or what stands in for one, and the ways
/// to have another or none.
class PhotoLine extends StatelessWidget {
  const PhotoLine({
    super.key,
    required this.photo,
    required this.hasPhoto,
    required this.picture,
    required this.invitation,
    required this.note,
    required this.onPick,
    required this.onTakeOff,
    this.margin = trayMargin,
  });

  final SmallPhotoController photo;
  final bool hasPhoto;

  /// Null until it can be shown.
  final Widget? picture;

  /// While there is nothing.
  final String invitation;

  /// What is there. Null while there is nothing.
  final String? note;

  final VoidCallback onPick;
  final VoidCallback onTakeOff;
  final double margin;

  static const _side = 40.0;

  @override
  Widget build(BuildContext context) => Obx(() {
    final isAdding = photo.isAdding.value;
    final problem = photo.problem.value;
    final note = this.note;
    final warningMargin = EdgeInsets.fromLTRB(margin, 6, margin, 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo.isRefused.value)
          WarningCard(
            title: '넣지 않았어요',
            note: '화면이나 서류가 찍힌 사진 같아요. 환자 정보가 보일 수 있어요',
            margin: warningMargin,
          )
        else if (problem != null)
          WarningCard(title: '넣지 못했어요', note: problem, margin: warningMargin),
        TrayLine(
          margin: margin,
          children: [
            ExcludeSemantics(
              child: Container(
                width: _side,
                height: _side,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: context.colors.mutedSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: isAdding || picture != null
                    ? DevelopingPhoto(
                        isLoading: isAdding,
                        picked: photo.picked.value,
                        photo: picture,
                      )
                    : Icon(
                        Icons.image_outlined,
                        size: 20,
                        color: context.colors.icon,
                      ),
              ),
            ),
            Expanded(
              child: TrayNote(
                isAdding
                    ? '사진 넣는 중'
                    : note == null
                    ? invitation
                    : hasPhoto && photo.isUnsure.value
                    ? '환자 정보가 보이는 사진은 빼주세요'
                    : note,
              ),
            ),
            TrayAction(
              label: hasPhoto ? '바꾸기' : '사진 고르기',
              onTap: isAdding ? null : onPick,
            ),
            if (note != null)
              TrayAction(label: '빼기', onTap: isAdding ? null : onTakeOff),
          ],
        ),
      ],
    );
  });
}
