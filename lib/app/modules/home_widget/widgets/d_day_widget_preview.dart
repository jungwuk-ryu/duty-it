import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/decor/widgets/beside_d_day.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_d_day.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The widget of the D-day as it will look at home. A photo fills it on an
/// iPhone, and stands in its corner elsewhere.
class DDayWidgetPreview extends StatelessWidget {
  const DDayWidgetPreview({
    super.key,
    required this.dDay,
    this.beside,
    this.hidesNames = false,
    this.now,
  });

  static const size = 156.0;
  static const _picture = 54.0;

  final WidgetDDay dDay;
  final BesideDDay? beside;
  final bool hidesNames;

  /// Now by Korea's wall clock.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now().toUtc().seoulWallTime;
    final figure = dDay.figure(now);
    if (figure == null) {
      return HomeWidgetSurface(
        width: size,
        height: size,
        child: HomeWidgetNotice(
          header: HomeWidgetKind.dDay.displayName,
          title: WidgetDDay.noneTitle,
          text: WidgetDDay.noneText,
        ),
      );
    }
    final beside = switch (this.beside) {
      PhotoBeside(image: null) => null,
      PhotoBeside() when hidesNames => null,
      final beside => beside,
    };
    final photo = switch (beside) {
      PhotoBeside(:final image?)
          when defaultTargetPlatform == TargetPlatform.iOS =>
        image,
      _ => null,
    };
    final colors = context.colors;
    final marks = dDay.momentAt(now)?.marks ?? '';
    return HomeWidgetSurface(
      width: size,
      height: size,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 14),
      background: photo == null
          ? null
          : _Photo(OwnImage(photo, fit: BoxFit.cover)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: photo == null
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    AppUtils.keepWords(dDay.name(hidesNames: hidesNames)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: photo == null ? colors.text : Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.3,
                      height: 1.3,
                    ),
                  ),
                ),
                if (beside != null && photo == null)
                  SizedBox.square(
                    dimension: _picture,
                    child: BesideDDayPicture(beside, radius: 14),
                  ),
              ],
            ),
          ),
          Text(
            figure,
            style: TextStyle(
              color: photo == null ? colors.text : Colors.white,
              fontSize: 33,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
              height: 1.15,
            ),
          ),
          Text(
            dDay.line(now),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: photo == null ? colors.muted : const Color(0xE6FFFFFF),
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: -.2,
              height: 1.35,
            ),
          ),
          if (marks.isNotEmpty && photo == null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: CustomPaint(
                size: const Size(double.infinity, 7),
                painter: _MarksPainter(
                  marks,
                  colors: DutyColors.of(context),
                  isDark: Theme.of(context).brightness == Brightness.dark,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// All of the widget, dark enough at its foot for white words.
class _Photo extends StatelessWidget {
  const _Photo(this.photo);

  final Widget photo;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      photo,
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0x2E000000), Color(0xB8000000)],
            stops: [.2, .45, 1],
          ),
        ),
      ),
    ],
  );
}

/// The days until then: a bar for each shift, and a dot for a day off.
class _MarksPainter extends CustomPainter {
  const _MarksPainter(this.marks, {required this.colors, required this.isDark});

  final String marks;
  final DutyColors colors;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / marks.length;
    final width = (step - 1.6).clamp(1.5, 7.0);
    for (final (index, mark) in marks.split('').indexed) {
      final center = Offset(step * (index + .5), size.height / 2);
      final tone = switch (mark.toLowerCase()) {
        'd' => colors.day,
        'e' => colors.evening,
        'n' => colors.night,
        'c' || 's' => colors.education,
        _ => null,
      };
      if (tone == null) {
        canvas.drawCircle(
          center,
          (width / 2).clamp(1, 1.8),
          Paint()
            ..color = (mark == 'o' ? colors.off : colors.education).ink
                .withValues(alpha: .5),
        );
        continue;
      }
      final isOver = mark == mark.toLowerCase() && mark != 's';
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: width, height: size.height),
          Radius.circular(width / 2),
        ),
        Paint()
          ..color = (isDark ? tone.chart : tone.bottom).withValues(
            alpha: isOver ? .34 : 1,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      old.marks != marks || old.colors != colors || old.isDark != isDark;
}
