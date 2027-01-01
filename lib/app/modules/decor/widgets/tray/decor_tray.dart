import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/d_day_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/paper_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tape_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/text_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_sheet.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:duty_it/app/widgets/tray_frame.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The tools to decorate the calendar with, beside it, where a wide window has
/// a column. There is room for all they have to offer.
class DecorPane extends StatelessWidget {
  const DecorPane({super.key, required this.isTyping});

  /// Whether the keyboard has taken the lower half of the window.
  final bool isTyping;

  @override
  Widget build(BuildContext context) {
    final decor = Get.find<DecorController>();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '꾸미기',
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: SheetColumn.corners,
          boxShadow: wideSheetShadows,
        ),
        child: Material(
          color: context.colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: SheetColumn.corners,
            side: BorderSide(color: context.colors.border, width: .5),
          ),
          clipBehavior: Clip.antiAlias,
          child: TraySpread(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                _Head(decor),
                Expanded(child: _ToolTray(decor)),
                if (!isTyping) ...[
                  const SizedBox(height: 6),
                  _Tools(decor),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tools to decorate the calendar with, in the place of the tab bar.
class DecorTray extends StatelessWidget {
  const DecorTray({super.key});

  /// Close to the height of the tallest, so that the calendar stays where it
  /// is from one tool to the next.
  static const _minHeight = 154.0;

  @override
  Widget build(BuildContext context) {
    final decor = Get.find<DecorController>();
    final media = MediaQuery.of(context);
    // The keyboard takes the room of everything that can wait.
    final isTyping = media.viewInsets.bottom > 0;
    return TrayFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Head(decor),
          Flexible(
            child: Obx(
              () => _Unfolding(
                isOpen: decor.isSorting,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: isTyping ? 0 : _minHeight,
                    // On a low screen, or with very large text, some of the
                    // calendar has to stay in sight.
                    maxHeight:
                        (media.size.height - media.viewInsets.bottom) *
                        (decor.isSorting ? .6 : .42),
                  ),
                  child: SingleChildScrollView(child: _ToolTray(decor)),
                ),
              ),
            ),
          ),
          SizedBox(height: isTyping ? 10 : 6),
          if (!isTyping) _Tools(decor),
        ],
      ),
    );
  }
}

/// Goes smoothly from one height to the other as it opens and closes. What
/// else changes it, such as the keyboard, has it there at once.
class _Unfolding extends StatefulWidget {
  const _Unfolding({required this.isOpen, required this.child});

  final bool isOpen;
  final Widget child;

  @override
  State<_Unfolding> createState() => _UnfoldingState();
}

class _UnfoldingState extends State<_Unfolding> {
  bool _isMoving = false;

  @override
  void didUpdateWidget(_Unfolding old) {
    super.didUpdateWidget(old);
    if (old.isOpen != widget.isOpen) _isMoving = true;
  }

  @override
  Widget build(BuildContext context) => AppAnimatedSize(
    duration: _isMoving ? DuoMotion.duration : const Duration(milliseconds: 1),
    onEnd: () => setState(() => _isMoving = false),
    child: widget.child,
  );
}

class _ToolTray extends StatelessWidget {
  const _ToolTray(this.decor);

  final DecorController decor;

  @override
  Widget build(BuildContext context) => Obx(
    () => switch (decor.tool.value) {
      DecorTool.item => ItemTray(decor),
      DecorTool.tape => TapeTray(decor),
      DecorTool.text => TextTray(decor),
      DecorTool.dDay => DDayTray(decor),
      DecorTool.paper => PaperTray(decor),
    },
  );
}

/// What is worked on, with the steps back and the way out.
class _Head extends StatelessWidget {
  const _Head(this.decor);

  final DecorController decor;

  void _finish(BuildContext context) {
    if (decor.isSorting) return decor.stopSorting();
    final page = Navigator.of(context).context;
    final offersAccount = decor.finish();
    if (!offersAccount) return;
    AppUtils.showSnackBar(
      '이 기기에 저장했어요',
      mainButton: SnackAction(
        label: '다른 기기에서도 보기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          if (page.mounted) unawaited(DutySyncSheet.show(page));
        },
      ),
      duration: const Duration(seconds: 5),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final (:title, :note) = decor.headline(
      picksUp: AdaptiveLayout.isWideWindow(context),
    );
    final words = Semantics(
      liveRegion: true,
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.35,
              ),
            ),
            Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
    final isStacked = stacksForText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _StepBack(
                icon: Icons.undo_rounded,
                label: '되돌리기',
                onTap: decor.book.canUndo ? decor.undo : null,
              ),
              _StepBack(
                icon: Icons.redo_rounded,
                label: '다시 하기',
                onTap: decor.book.canRedo ? decor.redo : null,
              ),
              const SizedBox(width: 6),
              Expanded(child: isStacked ? const SizedBox.shrink() : words),
              const SizedBox(width: 6),
              TrayDoneButton(onTap: () => _finish(context)),
            ],
          ),
          if (isStacked)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
              child: words,
            ),
        ],
      ),
    );
  });
}

class _StepBack extends StatelessWidget {
  const _StepBack({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon, size: 22),
    color: context.colors.text,
    disabledColor: context.colors.disabled,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
  );
}

class _Tools extends StatelessWidget {
  const _Tools(this.decor);

  final DecorController decor;

  static Widget _iconOf(DecorTool tool) => switch (tool) {
    DecorTool.item => const DecorIcon(DecorSign.item),
    DecorTool.tape => const DecorIcon(DecorSign.tape),
    DecorTool.text => const Icon(Icons.edit_outlined),
    DecorTool.dDay => const Icon(Icons.flag_outlined),
    DecorTool.paper => const Icon(Icons.wallpaper_rounded),
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '꾸미기 도구',
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Obx(
          () => Row(
            children: [
              for (final tool in DecorTool.values)
                Expanded(
                  child: _Tool(
                    icon: _iconOf(tool),
                    label: tool.label,
                    isOn: tool == decor.tool.value,
                    ground: dark ? colors.border : colors.surface,
                    onTap: () => decor.take(tool),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.label,
    required this.isOn,
    required this.ground,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final bool isOn;
  final Color ground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = isOn ? colors.text : colors.secondaryText;
    return Semantics(
      button: true,
      selected: isOn,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: isOn ? ground : ground.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 3,
              children: [
                IconTheme.merge(
                  data: IconThemeData(size: 20, color: ink),
                  child: icon,
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // The icon says it as well.
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.4),
                  style: TextStyle(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
