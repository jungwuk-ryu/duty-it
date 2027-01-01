import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_places.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_photo.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How a photo becomes an item, before one is asked for.
class OwnPhoto extends StatelessWidget {
  const OwnPhoto({super.key, required this.controller});

  final OwnItemController controller;

  static const _promise =
      '사진은 이 기기 안에서만 다듬고 바로 잊어요. '
      '계정에는 만든 스티커만 올라가요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final slots = controller.slots;
    return QuestionPage(
      title: '내 스티커 만들기',
      question: '내 물건을 달력에 붙여요',
      note: '사진 한 장이면 스티커가 돼요',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(problem, icon: Icons.image_not_supported_outlined),
        const OwnItemScene(),
        ImportSteps([
          ('사진을 골라요', '컵, 인형, 반려동물처럼 잘 보이는 게 좋아요'),
          if (controller.canFind.value)
            ('스티커로 만들 걸 톡 눌러요', '누른 것만 통째로 골라져요')
          else
            ('스티커로 만들 걸 손가락으로 둘러요', '조금 넉넉하게 둘러도 물건에 맞춰 드려요'),
          ('모습을 골라요', '말랑하게, 사진 그대로, 픽셀로 만들어 드려요'),
        ]),
        if (slots != null) OwnPlaces(items: controller.items, slots: slots),
        const RecordNote(_promise, top: 0),
      ],
      button: PhotoButtons(onPick: controller.pick, onTake: null),
      onBack: controller.leaveStep,
    );
  });
}

/// Something on a photo turning into an item on a day.
class OwnItemScene extends StatelessWidget {
  const OwnItemScene({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Container(
        height: 164,
        decoration: BoxDecoration(
          color: colors.subtleSurface,
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        // On the narrowest screens it gets smaller as a whole.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: 18,
            children: [
              const SizedBox(width: 134, height: 164, child: _Snapshot()),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.text,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: colors.canvas,
                ),
              ),
              const SizedBox(width: 134, height: 164, child: _Days()),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo of a cup on a table, with a line of light around the cup.
class _Snapshot extends StatelessWidget {
  const _Snapshot();

  static const _unit = 44.0;
  static const _rim = 3.0;

  @override
  Widget build(BuildContext context) {
    Widget cup({bool isLight = false}) {
      final shape = DecorItem.coffee.shape(ItemPose.day);
      return Image.asset(
        DecorItem.coffee.picture(ItemPose.day, isNight: false),
        width: shape.width * _unit,
        height: shape.height * _unit,
        color: isLight ? AppColors.white : null,
        colorBlendMode: BlendMode.srcIn,
        filterQuality: FilterQuality.medium,
      );
    }

    return Center(
      child: Transform.rotate(
        angle: -.05,
        child: Container(
          width: 116,
          height: 124,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2E141C28),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF7D8AA0),
                    Color(0xFF9A9FAC),
                    Color(0xFF8A6A52),
                    Color(0xFF6E5240),
                  ],
                  stops: [0, .6, .6, 1],
                ),
              ),
              child: Stack(
                alignment: const Alignment(0, .35),
                children: [
                  for (var i = 0; i < 12; i++)
                    Transform.translate(
                      offset: Offset.fromDirection(i * math.pi / 6, _rim),
                      child: cup(isLight: true),
                    ),
                  cup(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three days in a row, with the cup on the one in the middle.
class _Days extends StatelessWidget {
  const _Days();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return Center(
      child: Container(
        height: 112,
        padding: const EdgeInsets.fromLTRB(9, 0, 9, 13),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14141C28),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 5,
          children: [
            for (final (index, tone) in [
              duty.day,
              duty.off,
              duty.evening,
            ].indexed)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (index == 1)
                      const ItemPicture(
                        DecorItem.coffee,
                        pose: ItemPose.day,
                        unit: 25,
                      )
                    else
                      Text(
                        '${index + 11}',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Container(
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [tone.top, tone.bottom],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
