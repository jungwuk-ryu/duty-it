import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_items_sheet.dart';
import 'package:duty_it/app/modules/decor/widgets/own/sticker_edges.dart';
import 'package:duty_it/app/modules/decor/widgets/own/sticker_stage.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shows the item in each look, and keeps the one somebody likes.
class OwnLooks extends StatefulWidget {
  const OwnLooks({super.key, required this.controller});

  final OwnItemController controller;

  @override
  State<OwnLooks> createState() => _OwnLooksState();
}

class _OwnLooksState extends State<OwnLooks> with SignInRefresh {
  OwnItemController get _controller => widget.controller;

  /// The item was about to be saved when the login came up.
  bool _goesOn = false;

  void _signIn() {
    _goesOn = true;
    unawaited(Get.toNamed<void>(Routes.LOGIN));
  }

  @override
  void onSignedIn() => unawaited(_goOn());

  Future<void> _goOn() async {
    if (!_goesOn) return;
    _goesOn = false;
    await _controller.learnSlots();
    if (mounted) await _save();
  }

  Future<void> _save() async {
    if (_controller.isFull) {
      final hasRoom = await OwnItemsSheet.show(
        context,
        waiting: _controller.nameToSave,
      );
      if (!mounted || !(hasRoom ?? false)) return;
    }
    await _controller.save();
  }

  String get _label {
    if (!_controller.isSignedIn) return '로그인하고 저장하기';
    final slots = _controller.slots;
    if (slots == null) return '내 스티커에 저장';
    return _controller.isFull
        ? '저장하기 · $slots칸이 다 찼어요'
        : '내 스티커에 저장 · ${_controller.items.length + 1}/$slots칸';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = _controller.problem.value;
    final looks = _controller.looks;
    final chosen = _controller.look.value;
    final finish = _controller.finish.value;
    final isStacked = stacksForText(context);
    final cells = [
      for (final look in OwnLook.values)
        _Look(
          look,
          item: looks[look],
          isTried: looks.containsKey(look),
          isChosen: look == chosen,
          isWide: isStacked,
          onTap: () => _controller.takeLook(look),
        ),
    ];
    final isSignedIn = _controller.isSignedIn;
    return QuestionPage(
      title: '내 스티커 만들기',
      question: '어떤 모습으로 만들까요?',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(
            problem,
            key: const ValueKey('problem'),
            icon: Icons.sd_card_alert_outlined,
          ),
        StickerStage(
          key: const ValueKey('stage'),
          picture: looks[chosen]?.picture,
        ),
        KeyedSubtree(
          key: const ValueKey('looks'),
          child: isStacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: cells,
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [for (final cell in cells) Expanded(child: cell)],
                  ),
                ),
        ),
        LabeledField(
          key: const ValueKey('edge'),
          label: '테두리',
          child: StickerEdges(
            chosen: finish.edge,
            onChosen: (edge) =>
                _controller.takeFinish(finish.copyWith(edge: edge)),
          ),
        ),
        LabeledField(
          key: const ValueKey('shine'),
          label: '효과',
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: '효과',
            child: AppSegmentedControl(
              segments: [
                for (final shine in StickerShine.values)
                  AppSegment(value: shine, label: shine.label),
              ],
              selected: finish.shine,
              onSelected: (shine) =>
                  _controller.takeFinish(finish.copyWith(shine: shine)),
            ),
          ),
        ),
        LabeledField(
          key: const ValueKey('name'),
          label: '이름',
          child: DutyTextField(
            label: '이름',
            controller: _controller.name,
            hint: OwnItem.nameless,
            maxLength: OwnItem.maxName,
          ),
        ),
        RecordNote(
          '${isSignedIn ? '' : '스티커는 계정에 보관해서 저장할 때 로그인이 필요해요. '}'
          '고른 사진은 이 기기 밖으로 나가지 않아요',
          top: 0,
        ),
      ],
      button: AppNormalButton(
        text: _label,
        enabled: _controller.ready != null,
        loading: _controller.isSaving.value,
        onTap: isSignedIn ? _save : _signIn,
      ),
      onBack: _controller.leaveStep,
    );
  });
}

/// The item as it would look, with a word on how.
class _Look extends StatelessWidget {
  const _Look(
    this.look, {
    required this.item,
    required this.isTried,
    required this.isChosen,
    required this.isWide,
    required this.onTap,
  });

  final OwnLook look;

  /// Null while it is being made, and where it could not be.
  final ReadyItem? item;
  final bool isTried;
  final bool isChosen;

  /// Whether the words stand beside the picture rather than under it.
  final bool isWide;
  final VoidCallback onTap;

  static const _side = 56.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isMissing = isTried && item == null;
    final note = isMissing ? '이 사진으론 안 돼요' : look.note;
    final picture = SizedBox(
      width: _side,
      height: _side,
      child: AnimatedSwitcher(
        duration: DuoMotion.durationOf(context),
        child: switch (item?.picture) {
          null => const SizedBox.expand(),
          final picture => Align(
            alignment: Alignment.bottomCenter,
            child: NewItemPicture(picture, side: _side),
          ),
        },
      ),
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: isWide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          look.label,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: isMissing ? colors.disabled : colors.text,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -.3,
            height: 1.4,
          ),
        ),
        Text(
          note,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 12.5,
            letterSpacing: -.2,
            height: 1.4,
          ),
        ),
      ],
    );
    return MergeSemantics(
      child: RadioSemantics(
        isChosen: isChosen,
        child: Material(
          color: isChosen ? colors.surface : colors.mutedSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: isChosen
                ? BorderSide(color: colors.text, width: 2.5)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isMissing ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
              child: isWide
                  ? Row(
                      spacing: 14,
                      children: [
                        picture,
                        Expanded(child: words),
                      ],
                    )
                  : Column(spacing: 8, children: [picture, words]),
            ),
          ),
        ),
      ),
    );
  }
}
