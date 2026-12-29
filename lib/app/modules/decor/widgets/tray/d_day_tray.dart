import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The day to count down to, what to call it, and a photo to go with it.
class DDayTray extends StatefulWidget {
  const DDayTray(this.decor, {super.key});

  final DecorController decor;

  @override
  State<DDayTray> createState() => _DDayTrayState();
}

class _DDayTrayState extends State<DDayTray> {
  final _photo = DDayPhotoController.instance;

  DecorController get decor => widget.decor;

  @override
  void dispose() {
    // What came of the last one is not to stand here another time.
    _photo.forget();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final dDay = decor.dDay;
    final picks = decor.picks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picks.isEmpty)
          const TrayLine(
            children: [Expanded(child: TrayNote('앞으로 있는 일정이 여기에 나와요'))],
          )
        else
          TrayRow(
            label: '어느 날까지 셀까요',
            children: [
              for (final day in picks)
                TrayChip(
                  key: ValueKey(day),
                  label: [
                    dDay?.date == day ? dDay!.name : decor.nameFor(day),
                    DutyWords.shortDate(day),
                  ].where((part) => part.isNotEmpty).join(' '),
                  isOn: dDay?.date == day,
                  onTap: () => decor.pickDDay(day),
                ),
            ],
          ),
        TrayLine(
          children: dDay == null
              ? const [Expanded(child: TrayNote('달력에서 날을 누르거나 위에서 골라요'))]
              : [
                  Expanded(
                    child: TrayField(
                      key: ValueKey(dDay.date),
                      label: '디데이 이름',
                      hint: '이름',
                      maxLength: DDay.maxName,
                      text: dDay.name,
                      onChanged: decor.nameDDay,
                    ),
                  ),
                  TrayAction(label: '그만 세기', onTap: decor.stopCounting),
                ],
        ),
        if (dDay != null) ...[
          PatientNotice(dDay.name, onCover: decor.nameDDay),
          _PhotoLine(dDay, photo: _photo),
        ],
      ],
    );
  });
}

/// The photo beside the day, and the ways to another one.
class _PhotoLine extends StatelessWidget {
  const _PhotoLine(this.dDay, {required this.photo});

  final DDay dDay;
  final DDayPhotoController photo;

  static const _side = 40.0;

  @override
  Widget build(BuildContext context) => Obx(() {
    final isAdding = photo.isAdding.value;
    final problem = photo.problem.value;
    final colors = context.colors;
    final note = isAdding
        ? '사진을 넣고 있어요'
        : dDay.image == null
        ? '사진 한 장을 곁들여요'
        : photo.isUnsure.value
        ? '환자 정보가 보이는 사진은 빼주세요'
        : '카드에 곁들인 사진';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo.isRefused.value)
          const TrayWarning(
            title: '넣지 않았어요',
            note: '화면이나 서류가 찍힌 사진 같아요. 환자 정보가 보일 수 있어요',
          )
        else if (problem != null)
          TrayWarning(title: '넣지 못했어요', note: problem),
        TrayLine(
          children: [
            ExcludeSemantics(
              child: Container(
                width: _side,
                height: _side,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: colors.mutedSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: switch (dDay.picture) {
                  final picture? => OwnImage(picture.day, fit: BoxFit.cover),
                  null => Icon(
                    Icons.image_outlined,
                    size: 20,
                    color: colors.icon,
                  ),
                },
              ),
            ),
            Expanded(child: TrayNote(note)),
            if (dDay.image == null)
              TrayAction(label: '사진 고르기', onTap: isAdding ? null : photo.pick)
            else ...[
              TrayAction(label: '바꾸기', onTap: isAdding ? null : photo.pick),
              TrayAction(label: '빼기', onTap: isAdding ? null : photo.takeOff),
            ],
          ],
        ),
      ],
    );
  });
}
