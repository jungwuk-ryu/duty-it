import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_words.dart';
import 'package:duty_it/app/modules/diary/widgets/mood_face.dart';
import 'package:duty_it/app/modules/diary/widgets/photo_frame.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:flutter/material.dart';

/// A page of the diary to write on. Each letter is kept as it is typed.
class DiaryPaper extends StatelessWidget {
  const DiaryPaper(
    this.page, {
    super.key,
    required this.book,
    required this.roster,
    required this.now,
  });

  final DiaryPage page;
  final DiaryBook book;
  final DutyRoster roster;
  final DateTime now;

  static const _radius = 20.0;

  void _write(String field, String text) => book.edit(page.at, {field: text});

  @override
  Widget build(BuildContext context) {
    final isNight = Theme.of(context).brightness == Brightness.dark;
    final inks = PaperInks.on(page.paper, isNight: isNight);
    final title = DiaryWords.title(page.at, roster: roster, now: now);
    final photo = switch (page.photo) {
      final hash? => book.photos.find(hash),
      null => null,
    };
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '$title 일지',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x47000000),
              blurRadius: 24,
              spreadRadius: -16,
              offset: Offset(0, 14),
            ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: inks.outline, width: .5),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: PaperPainter(page.paper, isNight: isNight),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 62, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    switch (page.role) {
                      DiaryRole.nurse => _Facts(
                        page.day,
                        roster: roster,
                        inks: inks,
                      ),
                      DiaryRole.student => _Place(
                        page,
                        before: book.placeBefore(page.day),
                        inks: inks,
                        onChanged: (text) => _write(DiaryPage.placeField, text),
                      ),
                    },
                    MoodRow(
                      mood: page.mood,
                      inks: inks,
                      onChanged: (mood) =>
                          book.edit(page.at, {DiaryPage.moodField: mood?.name}),
                    ),
                    const SizedBox(height: 8),
                    for (final question in DiaryQuestion.values)
                      _Answer(
                        key: ValueKey(question),
                        question: question,
                        page: page,
                        inks: inks,
                        onChanged: (text) => _write(question.name, text),
                      ),
                    _Foot(page, photo: photo, inks: inks),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                top: 14,
                right: 84,
                child: ExcludeSemantics(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TapeStrip.title(
                      pattern: DiaryTapes.of(page.role),
                      text: title,
                      height: 34,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: 0,
                height: 56,
                child: DiaryItem(
                  page,
                  roster: roster,
                  room: const Size(58, 54),
                  most: 30,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tape at the head of what somebody wrote.
abstract final class DiaryTapes {
  static TapePattern of(DiaryRole role) => switch (role) {
    DiaryRole.nurse => TapePattern.check,
    DiaryRole.student => TapePattern.dot,
  };
}

/// What stands on a page, with its feet on the ground. It bounces as another
/// takes its place.
class DiaryItem extends StatefulWidget {
  const DiaryItem(
    this.page, {
    super.key,
    required this.roster,
    required this.room,
    required this.most,
  });

  final DiaryPage page;
  final DutyRoster roster;
  final Size room;
  final double most;

  /// How the living ones are on the day of a page: as the duty has them, and
  /// over a book for a student.
  static ItemPose poseOn(DiaryDay at, DutyRoster roster) => switch (at.role) {
    DiaryRole.nurse => ItemPoses.onRoster(at.day, roster),
    DiaryRole.student => ItemPose.study,
  };

  static DecorItem of(DiaryPage page) =>
      switch (DecorBook.current?.decor.value) {
        final decor? => decor.itemById(page.item),
        null => DecorItem.byId(page.item),
      } ??
      DecorItem.kong;

  @override
  State<DiaryItem> createState() => _DiaryItemState();
}

class _DiaryItemState extends State<DiaryItem> {
  bool _hasChanged = false;

  @override
  void didUpdateWidget(DiaryItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.item != widget.page.item) _hasChanged = true;
  }

  @override
  Widget build(BuildContext context) {
    final item = DiaryItem.of(widget.page);
    final pose = DiaryItem.poseOn(widget.page.at, widget.roster);
    final shape = item.shape(pose);
    return ExcludeSemantics(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ItemBounce(
          key: ValueKey(item.id),
          shape: shape,
          lands: _hasChanged,
          child: ItemPicture(
            item,
            pose: pose,
            unit: ItemPicture.unitFor(
              shape,
              width: widget.room.width,
              height: widget.room.height,
              most: widget.most,
            ),
          ),
        ),
      ),
    );
  }
}

/// What the roster knows of the duty. Only what was written down there: a duty
/// nobody noted an end of may well have run late.
class _Facts extends StatelessWidget {
  const _Facts(this.day, {required this.roster, required this.inks});

  final DateTime day;
  final DutyRoster roster;
  final PaperInks inks;

  @override
  Widget build(BuildContext context) {
    final shift = roster.shiftOn(day);
    final record = roster.dayOf(day);
    final overtime = record.overtimeMinutes;
    final facts = [
      for (final work in [?shift, ...roster.standbyWorkOn(day)])
        (
          Icons.schedule_rounded,
          '${DutyWords.clockOf(work.start)}–${DutyWords.clockOf(work.end)}',
        ),
      if (shift != null && overtime != null)
        (
          Icons.bolt_rounded,
          overtime == 0 ? '정시 퇴근' : '초과 ${DutyWords.length(overtime)}',
        ),
      if (shift != null && record.mealSkipped)
        (Icons.restaurant_rounded, '식사 못 함'),
    ];
    if (facts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final (icon, text) in facts)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: inks.fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  Icon(icon, size: 14, color: inks.secondary),
                  Flexible(
                    child: Text(
                      text,
                      style: TextStyle(
                        color: inks.secondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Text on a page that follows what is kept of it, whoever changed that.
mixin _WrittenText<T extends StatefulWidget> on State<T> {
  String get written;

  late final text = TextEditingController(text: written);
  final focus = FocusNode();

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (written == text.text) return;
    text.value = TextEditingValue(
      text: written,
      selection: TextSelection.collapsed(offset: written.length),
    );
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }
}

/// Where the practice is. It is the same place for weeks, so that of the page
/// before stands there until another one is written.
class _Place extends StatefulWidget {
  const _Place(
    this.page, {
    required this.before,
    required this.inks,
    required this.onChanged,
  });

  final DiaryPage page;
  final String before;
  final PaperInks inks;
  final ValueChanged<String> onChanged;

  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> with _WrittenText {
  @override
  String get written => widget.page.place;

  @override
  Widget build(BuildContext context) {
    final inks = widget.inks;
    TextStyle style(Color color) => TextStyle(
      color: color,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    const label = '실습지';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        spacing: 10,
        children: [
          ExcludeSemantics(child: _QuestionLabel(label, inks: inks)),
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: text,
                focusNode: focus,
                onChanged: widget.onChanged,
                maxLength: DiaryPage.maxPlace,
                textInputAction: TextInputAction.done,
                enableIMEPersonalizedLearning: false,
                onTapUpOutside: (_) => focus.unfocus(),
                style: style(inks.text),
                decoration: InputDecoration(
                  hintText: widget.before.isEmpty ? '과목 · 병동' : widget.before,
                  hintStyle: style(inks.muted),
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: inks.fill,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionLabel extends StatelessWidget {
  const _QuestionLabel(this.text, {required this.inks});

  final String text;
  final PaperInks inks;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: inks.muted,
      fontSize: 13,
      fontWeight: FontWeight.w700,
      height: 1.4,
    ),
  );
}

/// One of the questions of a page, with room for as much of an answer as
/// somebody feels like.
class _Answer extends StatefulWidget {
  const _Answer({
    super.key,
    required this.question,
    required this.page,
    required this.inks,
    required this.onChanged,
  });

  final DiaryQuestion question;
  final DiaryPage page;
  final PaperInks inks;
  final ValueChanged<String> onChanged;

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> with _WrittenText {
  /// So many letters are left when it is time to say so.
  static const _nearEnd = 100;

  @override
  String get written => widget.page.answerTo(widget.question);

  @override
  Widget build(BuildContext context) {
    final inks = widget.inks;
    final role = widget.page.role;
    final label = widget.question.labelFor(role);
    TextStyle style(Color color, FontWeight weight) => TextStyle(
      color: color,
      fontSize: 16,
      fontWeight: weight,
      height: 26 / 16,
    );
    // One that was put together out of two may be longer already.
    final limit = math.max(DiaryPage.maxText, written.characters.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CustomPaint(
          size: const Size(double.infinity, 1.5),
          painter: _DashPainter(inks.outline),
        ),
        GestureDetector(
          onTap: focus.requestFocus,
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: ExcludeSemantics(child: _QuestionLabel(label, inks: inks)),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            controller: text,
            focusNode: focus,
            onChanged: (text) {
              // What is still being put together goes beyond the end for a
              // moment.
              if (text.characters.length <= limit) widget.onChanged(text);
            },
            maxLength: limit,
            minLines: 2,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            // Keyboards are not to learn from it.
            enableIMEPersonalizedLearning: false,
            onTapUpOutside: (_) => focus.unfocus(),
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => isFocused && maxLength! - currentLength < _nearEnd
                ? Text(
                    '${math.max(0, maxLength - currentLength)}자 더 쓸 수 있어요',
                    style: TextStyle(color: inks.muted, fontSize: 12),
                  )
                : null,
            style: style(inks.text, FontWeight.w500),
            decoration: InputDecoration(
              hintText: widget.question.hintFor(role),
              hintStyle: style(inks.muted, FontWeight.w500),
              isCollapsed: true,
              border: InputBorder.none,
            ),
          ),
        ),
        PatientNotice(
          written,
          onCover: widget.onChanged,
          margin: const EdgeInsets.only(top: 4, bottom: 10),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// A line to tear along.
class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, math.min(4, size.width - x), size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}

/// When the page was begun, and the photo that stands on it.
class _Foot extends StatelessWidget {
  const _Foot(this.page, {required this.photo, required this.inks});

  final DiaryPage page;
  final ui.Image? photo;
  final PaperInks inks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 10,
      children: [
        Expanded(
          child: Text(
            DiaryWords.since(page),
            style: TextStyle(
              color: inks.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (photo case final photo?)
          Semantics(
            image: true,
            label: '사진',
            child: PhotoFrame(photo, size: 96, isNight: inks.isNight),
          ),
      ],
    ),
  );
}
