import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A line on the calendar tab for those who never said what they do: the
/// calendar can hold their duties too. Once answered or sent away it never
/// comes back.
class DutyInvitation extends StatelessWidget {
  const DutyInvitation({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<DutyStore>()) return const SizedBox.shrink();
    final store = Get.find<DutyStore>();
    return Obx(() {
      final shown =
          store.settings.value.role == null && !store.hidesInvitation.value;
      return AppAnimatedSize(
        child: shown
            ? _line(context, store)
            : const SizedBox(width: double.infinity),
      );
    });
  }

  Widget _line(BuildContext context, DutyStore store) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Material(
        color: colors.subtleSurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: () => chooseDutyRole(DutyRole.nurse),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 0, 11),
                    child: Row(
                      children: [
                        const _Letters(),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: '병원에서 일하세요?\n',
                              children: [
                                TextSpan(
                                  text: AppUtils.keepWords('캘린더에 근무표 넣기'),
                                  style: TextStyle(
                                    color: colors.link,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '다시 보지 않기',
              onPressed: store.hideInvitation,
              icon: Icon(Icons.close_rounded, size: 18, color: colors.muted),
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            ),
          ],
        ),
      ),
    );
  }
}

/// The duties of a ward, one over the other.
class _Letters extends StatelessWidget {
  const _Letters();

  static const _size = 28.0;
  static const _step = 20.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: _size + 2 * _step,
      height: _size,
      child: Stack(
        children: [
          for (final (index, id) in const ['D', 'E', 'N'].indexed)
            Positioned(
              left: index * _step,
              child: Container(
                foregroundDecoration: BoxDecoration(
                  border: Border.all(
                    color: context.colors.subtleSurface,
                    width: 1.5,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: DutyTile(DutyType.builtInById[id], size: _size),
              ),
            ),
        ],
      ),
    ),
  );
}
