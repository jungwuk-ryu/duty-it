import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:flutter/material.dart';

/// The job's shifts on one clock that runs from six in the morning to the
/// next. Where a shift falls in the day, how long it is and how it hands over
/// to the next one is seen before any time is read.
class JobShiftTimeline extends StatefulWidget {
  const JobShiftTimeline({super.key, required this.shifts})
    : assert(shifts.length > 0, 'There must be a shift to draw.');

  final List<JobShift> shifts;

  static Color colorOf(ShiftTime time, AppPalette colors) => switch (time) {
    ShiftTime.day => colors.shiftDay,
    ShiftTime.evening => colors.shiftEvening,
    ShiftTime.night => colors.shiftNight,
  };

  @override
  State<JobShiftTimeline> createState() => _JobShiftTimelineState();
}

class _JobShiftTimelineState extends State<JobShiftTimeline>
    with SingleTickerProviderStateMixin {
  // The bars grow in once, when they first come into view.
  late final _growth = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_lookForIt);
    _scroll = Scrollable.maybeOf(context)?.position;
    if (MediaQuery.disableAnimationsOf(context)) _growth.value = 1;
    if (!_growth.isDismissed) return;
    _scroll?.addListener(_lookForIt);
    _lookForIt();
  }

  bool _isLooking = false;

  // It has moved only once the frame of a scroll is laid out.
  void _lookForIt() {
    if (_isLooking) return;
    _isLooking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isLooking = false;
      _growOnceSeen();
    });
  }

  void _growOnceSeen() {
    if (!mounted || !_growth.isDismissed) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top > MediaQuery.sizeOf(context).height * .85) return;
    _scroll?.removeListener(_lookForIt);
    _growth.forward();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_lookForIt);
    _growth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shifts = widget.shifts;
    final (from, to) = _spanOf(shifts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, shift) in shifts.indexed) ...[
          if (index > 0) const SizedBox(height: 16),
          _ShiftName(shift: shift),
          const SizedBox(height: 8),
          SizedBox(
            height: 10,
            child: CustomPaint(
              painter: _BarPainter(
                shift: shift,
                from: from,
                to: to,
                growth: _growth.drive(
                  CurveTween(
                    // One after another, as the day goes.
                    curve: Interval(
                      .12 * math.min(index, 4),
                      1,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                ),
                color: JobShiftTimeline.colorOf(shift.time, colors),
                track: colors.canvas,
              ),
            ),
          ),
        ],
        const SizedBox(height: 7),
        ExcludeSemantics(
          child: _Clock(from: from, to: to),
        ),
      ],
    );
  }
}

class _ShiftName extends StatelessWidget {
  const _ShiftName({required this.shift});

  final JobShift shift;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = shift.name.isEmpty ? '출퇴근' : shift.name;
    return Semantics(
      label:
          '$name, ${JobShift.spoken(shift.start)}부터 '
          '${JobShift.spoken(shift.end)}까지',
      excludeSemantics: true,
      // Large text sets the hours under the name.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(
            name,
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          Text(
            shift.range,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// A shift on a track cut at six, noon, six and midnight.
class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.shift,
    required this.from,
    required this.to,
    required this.growth,
    required this.color,
    required this.track,
  }) : super(repaint: growth);

  final JobShift shift;
  final int from;
  final int to;
  final Animation<double> growth;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    double x(num minute) => size.width * (minute - from) / (to - from);
    final end = Radius.circular(size.height / 2);
    const cut = Radius.circular(1.5);

    final stops = [from, for (final at in _quarters(from, to)) at, to];
    for (var i = 0; i + 1 < stops.length; i++) {
      final isFirst = i == 0;
      final isLast = i + 2 == stops.length;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            x(stops[i]) + (isFirst ? 0 : 1),
            0,
            x(stops[i + 1]) - (isLast ? 0 : 1),
            size.height,
          ),
          topLeft: isFirst ? end : cut,
          bottomLeft: isFirst ? end : cut,
          topRight: isLast ? end : cut,
          bottomRight: isLast ? end : cut,
        ),
        Paint()..color = track,
      );
    }

    final grown = growth.value;
    if (grown == 0) return;
    final start = x(shift.start);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          start,
          0,
          start + math.max(size.height, (x(shift.end) - start) * grown),
          size.height,
        ),
        end,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.shift != shift ||
      old.from != from ||
      old.to != to ||
      old.color != color ||
      old.track != track;
}

/// The hours under the tracks, or only noon and midnight where large text
/// leaves no room for more.
class _Clock extends StatelessWidget {
  const _Clock({required this.from, required this.to});

  final int from;
  final int to;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final perMinute = width / (to - from);
        final fitsAll = perMinute * 360 >= scaler.scale(62);
        return SizedBox(
          height: scaler.scale(16),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final minute in [
                if (from % 360 == 0) from,
                ..._quarters(from, to),
                if (to % 360 == 0) to,
              ])
                if (fitsAll || minute % 720 == 0)
                  Positioned(
                    left: (minute - from) * perMinute,
                    child: FractionalTranslation(
                      // The first and the last stay inside the track's ends.
                      translation: Offset(
                        minute == from
                            ? 0
                            : (to - minute) * perMinute < scaler.scale(24)
                            ? -1
                            : -.5,
                        0,
                      ),
                      child: _Hour(minute),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _Hour extends StatelessWidget {
  const _Hour(this.minute);

  final int minute;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.muted;
    final (icon, text) = switch (minute % 1440) {
      0 => (Icons.nightlight_round, '밤 12시'),
      720 => (Icons.wb_sunny_rounded, '낮 12시'),
      final early when early < 720 => (null, '오전 ${early ~/ 60}시'),
      final late => (null, '오후 ${late ~/ 60 - 12}시'),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: color, applyTextScaling: true),
          const SizedBox(width: 3),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

/// The whole of a job's shifts on one thin line, for where there is no room
/// for the clock: a job that rotates fills the day, a night job its end.
class JobShiftStrip extends StatelessWidget {
  const JobShiftStrip({super.key, required this.shifts});

  final List<JobShift> shifts;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CustomPaint(
      size: const Size(double.infinity, 6),
      painter: _StripPainter(
        shifts: shifts,
        colors: [
          for (final shift in shifts)
            JobShiftTimeline.colorOf(shift.time, colors),
        ],
        track: colors.canvas,
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  const _StripPainter({
    required this.shifts,
    required this.colors,
    required this.track,
  });

  final List<JobShift> shifts;
  final List<Color> colors;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final (from, to) = _spanOf(shifts);
    double x(int minute) => size.width * (minute - from) / (to - from);
    final round = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, round),
      Paint()..color = track,
    );
    for (final (index, shift) in shifts.indexed) {
      final bar = Rect.fromLTRB(x(shift.start), 0, x(shift.end), size.height);
      // A sliver of the track keeps a shift apart from the one it follows.
      canvas.drawRRect(
        RRect.fromLTRBR(
          math.max(0, bar.left - 1.5),
          0,
          math.min(size.width, bar.right + 1.5),
          size.height,
          round,
        ),
        Paint()..color = track,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, round),
        Paint()..color = colors[index],
      );
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.shifts != shifts || old.track != track;
}

/// The stretch of the clock to draw [shifts] on, in minutes: a whole day from
/// six in the morning, and more where a shift starts earlier or ends later.
(int from, int to) _spanOf(List<JobShift> shifts) {
  const hour = 60;
  return (
    math.min(
      6 * hour,
      shifts.map((shift) => shift.start ~/ hour * hour).reduce(math.min),
    ),
    math.max(
      30 * hour,
      shifts.map((shift) => (shift.end / hour).ceil() * hour).reduce(math.max),
    ),
  );
}

/// Six, noon, six and midnight between [from] and [to].
Iterable<int> _quarters(int from, int to) sync* {
  for (var at = (from ~/ 360 + 1) * 360; at < to; at += 360) {
    yield at;
  }
}
