import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_grid.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// How a calendar shows a duty.
enum MarkKind {
  /// Writing on a filled area.
  fill,

  /// Writing on the ground of the calendar.
  writing,

  /// The whole cell is filled.
  tint,

  /// Print on paper that somebody took a photo of.
  print,
}

/// What a mark looks like.
class MarkLook {
  const MarkLook({
    required this.kind,
    required this.color,
    this.shape,
    this.ink,
  });

  final MarkKind kind;

  /// Of the filled area, or of the writing where there is none.
  final CaptureColor color;

  /// Of its writing. Null for a mark without any.
  final CaptureShape? shape;

  /// The colour of writing on a filled area.
  final CaptureColor? ink;

  /// How far this is from [other], if the two may be the same mark on
  /// different pictures of one calendar: null for two that are not. Letters as
  /// alike as D and O may both be near, so the nearest is the one.
  double? distanceTo(MarkLook other) {
    if (kind != other.kind) return null;
    final apart = color.distanceTo(other.color);
    final (own, its) = (shape, other.shape);
    if (own == null && its == null) return apart < 26 ? apart / 1000 : null;
    if (own == null || its == null) return null;
    // The light on a photo gives it another colour each time.
    if (kind != MarkKind.print && apart > 48) return null;
    final unlike = 1 - own.likeness(its);
    if (unlike > .045) return null;
    if ((ink, other.ink) case (final ink?, final other?)
        when ink.distanceTo(other) > 80) {
      return null;
    }
    return math.log(own.aspect / its.aspect).abs() < .12 ? unlike : null;
  }

  /// Whether this may be the same mark on another picture of one calendar.
  bool isSameAs(MarkLook other) => distanceTo(other) != null;
}

/// A mark that some days have in common: what a duty looks like on the
/// picture. What it means is for [CaptureNames] and the person to say.
class CaptureMark {
  const CaptureMark({
    required this.days,
    required this.look,
    required this.box,
    required this.sample,
  });

  /// The days that have it.
  final List<int> days;
  final MarkLook look;

  /// Where it looks most like itself, and the day that is.
  final CaptureBox box;
  final int sample;
}

/// What a day says.
class CaptureDay {
  const CaptureDay(
    this.cell, {
    this.mark,
    this.box,
    this.isUnsure = false,
    this.isHidden = false,
  });

  final CaptureCell cell;

  /// The place of its mark in the list of marks. Null for none.
  final int? mark;
  final CaptureBox? box;

  /// Whether the mark is only like the others of its kind, or, without one,
  /// whether something else is where it would be.
  final bool isUnsure;

  /// Whether the picture does not show it at all.
  final bool isHidden;
}

/// The marks of a month, the most common first, and which day has which.
class CaptureMarks {
  const CaptureMarks(this.days, this.marks, this.ground);

  factory CaptureMarks.read(
    CaptureImage image,
    CaptureGrid grid,
    List<CaptureCell> cells,
  ) => _MarkReader(image, grid, cells).read();

  final List<CaptureDay> days;
  final List<CaptureMark> marks;

  /// What the calendar lies on.
  final CaptureColor ground;
}

/// A patch taken for the mark of a day.
class _Member {
  _Member(this.day, this.box, this.color, this.shape, {this.ink});

  /// The place of the day in the month, from 0.
  final int day;
  final CaptureBox box;
  final CaptureColor color;
  final CaptureShape? shape;

  /// The colour of the writing on a filled area.
  final CaptureColor? ink;

  double distance = 0;
  bool isUnsure = false;
}

class _Group {
  _Group(this.members, this.kind) {
    settle();
  }

  _Group._like(_Group other)
    : members = [],
      kind = other.kind,
      color = other.color,
      ink = other.ink,
      shape = other.shape;

  final List<_Member> members;
  final MarkKind kind;
  late CaptureColor color;
  CaptureColor? ink;
  CaptureShape? shape;

  void settle() {
    color = _median([for (final member in members) member.color]);
    final inks = [for (final member in members) ?member.ink];
    ink = inks.isEmpty ? null : _median(inks);
    final shapes = [for (final member in members) ?member.shape];
    shape = shapes.isEmpty ? null : CaptureShape.mean(shapes);
  }

  static CaptureColor _median(List<CaptureColor> colors) => CaptureColor(
    medianOf([for (final color in colors) color.red]),
    medianOf([for (final color in colors) color.green]),
    medianOf([for (final color in colors) color.blue]),
  );

  /// Letters as alike as D and O fall together at first. A picture draws a
  /// letter the same every time, though, so a group made of two halves that
  /// are each much more alike than the two are is two marks.
  List<_Group> split() {
    if (members.length < 4 || shape == null) return [this];
    if (members.any((member) => member.shape == null)) return [this];
    double apart(CaptureShape a, CaptureShape b) => 1 - a.likeness(b);

    final far = sortedBy(
      members,
      (member) => -apart(member.shape!, shape!),
    ).first.shape!;
    var first = far;
    var second = sortedBy(
      members,
      (member) => -apart(member.shape!, far),
    ).first.shape!;
    var halves = (<_Member>[], <_Member>[]);
    for (var round = 0; round < 6; round++) {
      halves = ([], []);
      for (final member in members) {
        final isFirst =
            apart(member.shape!, first) <= apart(member.shape!, second);
        (isFirst ? halves.$1 : halves.$2).add(member);
      }
      if (halves.$1.length < 2 || halves.$2.length < 2) return [this];
      first = CaptureShape.mean([for (final m in halves.$1) m.shape!]);
      second = CaptureShape.mean([for (final m in halves.$2) m.shape!]);
    }
    final between = apart(first, second);
    final within =
        [
          for (final member in halves.$1) apart(member.shape!, first),
          for (final member in halves.$2) apart(member.shape!, second),
        ].fold(0.0, (sum, value) => sum + value) /
        members.length;
    if (between < .035 || between < within * 3.5) return [this];
    return [_Group(halves.$1, kind), _Group(halves.$2, kind)];
  }
}

class _MarkReader {
  _MarkReader(this.image, this.grid, this.cells);

  final CaptureImage image;
  final CaptureGrid grid;
  final List<CaptureCell> cells;

  late final double _dateHeight = grid.dateHeight;
  late final CaptureColor _ground;
  late List<CellPatches> _found;

  /// What each cell is filled with, on a calendar that fills them, and what
  /// such a calendar lies on.
  List<CaptureColor>? _tints;
  CaptureColor? _page;

  CaptureMarks read() {
    final isIndented = cells.first.box.left > cells[6].box.left;
    _ground = image
        .commonColor(
          CaptureBox(
            math.max(0, isIndented ? 0 : cells.first.box.left),
            math.max(0, cells.first.box.top),
            image.width,
            math.min(image.height, cells.last.box.bottom),
          ),
          step: 3,
        )
        .color;
    _found = [
      for (final cell in cells) CellPatches.of(image, grid, cell, _ground),
    ];
    _lookForTints();

    return _result(_tints != null ? _tinted() : _marked());
  }

  void _lookForTints() {
    ({CaptureColor color, double share}) commonOf(
      CaptureCell cell,
      double top,
      num bottom,
    ) => image.commonColor(
      CaptureBox(
        math.max(0, cell.box.left + 3),
        math.max(0, top.round()),
        math.min(image.width, cell.box.right - 3),
        math.min(image.height, bottom.round()),
      ),
      step: 2,
    );

    final common = [
      for (final cell in cells)
        commonOf(cell, cell.baseline + 3, cell.box.bottom - 3),
    ];
    // What only lies under the date is a mark of its own, however large.
    final tinted = [
      for (final (i, cell) in cells.indexed)
        if (common[i] case (:final color, :final share)
            when share > .3 && color.distanceTo(_ground) > 30)
          if (commonOf(
                cell,
                cell.baseline - _dateHeight,
                cell.baseline,
              ).color.distanceTo(color) <
              30)
            color,
    ];
    if (tinted.length < cells.length * .35) return;
    final tints = _tints = [for (final cell in common) cell.color];
    _found = [
      for (final (i, cell) in cells.indexed)
        CellPatches.of(image, grid, cell, tints[i]),
    ];
  }

  /// On a calendar that fills its cells the colour is the mark. The writing at
  /// the height most have some helps to tell two alike.
  List<_Group> _tinted() {
    final tints = _tints!;
    final page = image.commonColor(
      CaptureBox(
        0,
        0,
        image.width,
        math.max(20, (grid.baselines.first - _dateHeight * 1.6).round()),
      ),
      step: 3,
    );
    _page = page.color;
    bool isBare(int day) =>
        page.share > .4 && tints[day].distanceTo(page.color) < 26;
    Iterable<CapturePatch> linesOf(int day) => _found[day].patches.where(
      (patch) => !patch.isFill && !patch.isOnDateLine,
    );

    final tops = [
      for (var i = 0; i < cells.length; i++)
        if (!isBare(i))
          ?sortedBy(
            linesOf(i).where(
              (line) => line.top > -.03 && line.box.height < _dateHeight * 2.4,
            ),
            (line) => line.top,
          ).firstOrNull?.top,
    ];
    final height = medianOf(tops);
    final reach = math.max(_dateHeight * .6 / grid.rowHeight, .035);
    final members = <_Member>[];
    for (final (i, cell) in cells.indexed) {
      var line = sortedBy(
        linesOf(i).where((line) => (line.top - height).abs() <= reach),
        (line) => (line.top - height).abs(),
      ).firstOrNull;
      if (line != null && line.box.height > _dateHeight * 2.4) line = null;
      if (isBare(i) && line == null) continue;
      members.add(
        _Member(
          i,
          line?.box ?? cell.box,
          tints[i],
          line == null
              ? null
              : PatchWriting.on(image, line.box, tints[i]).shape,
        ),
      );
    }
    return _group(members, MarkKind.tint);
  }

  /// Marks stand at the same height in every cell: finds the height whose
  /// patches make the best set of marks.
  List<_Group> _marked() {
    ({double score, MarkKind kind, List<_Member> members, List<_Group> groups})?
    best;
    for (final level in _levels()) {
      final largest = <int, CapturePatch>{};
      for (final (day, patch) in level.patches) {
        final known = largest[day];
        if (known == null || patch.size > known.size) largest[day] = patch;
      }
      final members = [
        for (final MapEntry(key: day, value: patch) in largest.entries)
          _memberOf(day, patch),
      ];
      final groups = _group(members, level.kind);
      final repeated = groups.fold(
        0,
        (sum, group) =>
            group.members.length > 1 ? sum + group.members.length : sum,
      );
      final score =
          repeated -
          groups.length * .55 +
          (level.kind == MarkKind.fill ? repeated * .08 : 0) -
          level.top * 3;
      if (best == null || score > best.score) {
        best = (
          score: score,
          kind: level.kind,
          members: members,
          groups: groups,
        );
      }
    }
    if (best == null) return const [];
    if (best.kind == MarkKind.fill && best.members.length >= 6) {
      best.groups.addAll(_unfilled(best.members));
    }
    return best.groups;
  }

  _Member _memberOf(int day, CapturePatch patch) {
    if (patch.isFill) {
      final writing = PatchWriting.inside(image, patch);
      return _Member(
        day,
        patch.box,
        patch.color,
        writing?.shape,
        ink: writing?.ink,
      );
    }
    final writing = PatchWriting.on(image, patch.box, _ground);
    return _Member(day, patch.box, writing.ink!, writing.shape);
  }

  List<({MarkKind kind, double top, List<(int, CapturePatch)> patches})>
  _levels() {
    final levels =
        <({MarkKind kind, double top, List<(int, CapturePatch)> patches})>[];
    final reach = math.max(_dateHeight * .42 / grid.rowHeight, .022);
    for (final kind in [MarkKind.fill, MarkKind.writing]) {
      var left = sortedBy([
        for (final (day, cell) in _found.indexed)
          for (final patch in cell.patches)
            if (!patch.isOnDateLine && patch.isFill == (kind == MarkKind.fill))
              (day, patch),
      ], (entry) => entry.$2.top);
      for (var i = 0; i < 6; i++) {
        var most = 0;
        List<(int, CapturePatch)> chosen = const [];
        for (final (_, patch) in left) {
          final near = [
            for (final entry in left)
              if ((entry.$2.top - patch.top).abs() <= reach) entry,
          ];
          final days = {for (final (day, _) in near) day}.length;
          if (days > most) {
            most = days;
            chosen = near;
          }
        }
        if (most < 2) break;
        final taken = {for (final (_, patch) in chosen) patch};
        left = [
          for (final entry in left)
            if (!taken.contains(entry.$2)) entry,
        ];
        levels.add((
          kind: kind,
          top: medianOf([for (final (_, patch) in chosen) patch.top]),
          patches: chosen,
        ));
      }
    }
    return levels;
  }

  /// Some calendars fill the duties but not the days off: writing at the same
  /// height as [members] that more than one day has.
  List<_Group> _unfilled(List<_Member> members) {
    final middle = medianOf([
      for (final member in members)
        member.box.centerY - cells[member.day].baseline,
    ]);
    final marked = {for (final member in members) member.day};
    final others = <_Member>[];
    for (final (i, cell) in cells.indexed) {
      if (marked.contains(i)) continue;
      double off(CapturePatch line) =>
          (line.box.centerY - cell.baseline - middle).abs();
      final line = sortedBy(
        _found[i].patches.where(
          (patch) =>
              !patch.isFill &&
              !patch.isOnDateLine &&
              off(patch) < _dateHeight * .6 &&
              patch.box.height < _dateHeight * 1.7,
        ),
        off,
      ).firstOrNull;
      if (line != null) others.add(_memberOf(i, line));
    }
    if (others.length < 2) return const [];
    return [
      for (final group in _group(others, MarkKind.writing))
        if (group.members.length > 1) group,
    ];
  }

  static double _distance(
    ({CaptureColor color, CaptureColor? ink, CaptureShape? shape}) mark,
    _Group group,
  ) {
    final kind = group.kind;
    final apart = mark.color.distanceTo(group.color);
    final (color: _, :ink, :shape) = mark;
    final other = group.shape;
    // With nothing but a colour to go by, a shade makes the difference.
    if (shape == null && other == null) {
      return apart / (kind == MarkKind.tint ? 26 : 66);
    }
    var byColor = apart / (kind == MarkKind.writing ? 110 : 66);
    if ((ink, group.ink) case (final ink?, final other?)) {
      byColor = math.max(byColor, ink.distanceTo(other) / 110);
    }
    if (shape == null || other == null) return math.max(byColor, .6) + .5;
    var byShape = (1 - shape.likeness(other)) / .12;
    final byWidth = math.log(shape.aspect / other.aspect).abs() / .3;
    // Of the same colour a smudged letter is still taken for the same.
    if (kind != MarkKind.writing && byColor < .45) byShape *= .55;
    return math.max(byColor, math.max(byShape, byWidth * .9)) +
        math.min(byColor, byShape) * .15;
  }

  static ({CaptureColor color, CaptureColor? ink, CaptureShape? shape}) _lookOf(
    _Member member,
  ) => (color: member.color, ink: member.ink, shape: member.shape);

  static (_Group, double)? _nearest(_Member member, Iterable<_Group> groups) {
    (_Group, double)? best;
    for (final group in groups) {
      final distance = _distance(_lookOf(member), group);
      if (best == null || distance < best.$2) best = (group, distance);
    }
    return best;
  }

  /// Puts alike marks together.
  static List<_Group> _group(List<_Member> members, MarkKind kind) {
    var groups = <_Group>[];
    for (final member in members) {
      final nearest = _nearest(member, groups);
      if (nearest != null && nearest.$2 < 1) {
        nearest.$1.members.add(member);
        nearest.$1.settle();
      } else {
        groups.add(_Group([member], kind));
      }
    }
    for (var round = 0; round < 3; round++) {
      final next = [for (final group in groups) _Group._like(group)];
      for (final member in members) {
        _nearest(member, next)!.$1.members.add(member);
      }
      groups = [
        for (final group in next)
          if (group.members.isNotEmpty) group..settle(),
      ];
      for (var i = 0; i < groups.length; i++) {
        for (var j = groups.length - 1; j > i; j--) {
          final other = groups[j];
          final distance = _distance((
            color: other.color,
            ink: other.ink,
            shape: other.shape,
          ), groups[i]);
          if (distance >= .8) continue;
          groups[i].members.addAll(other.members);
          groups[i].settle();
          groups.removeAt(j);
        }
      }
    }
    groups = [for (final group in groups) ...group.split()];
    // One of its own that is nearly like a common one is asked about.
    for (var i = groups.length - 1; i >= 0; i--) {
      if (groups[i].members.length != 1) continue;
      final member = groups[i].members.single;
      final nearest = _nearest(
        member,
        groups.where(
          (group) => group.members.length > 1 && !identical(group, groups[i]),
        ),
      );
      if (nearest == null || nearest.$2 >= 1.75) continue;
      member.isUnsure = true;
      nearest.$1.members.add(member);
      groups.removeAt(i);
    }
    for (final group in groups) {
      for (final member in group.members) {
        member.distance = _distance(_lookOf(member), group);
        if (member.distance > 1.15) member.isUnsure = true;
      }
    }
    return groups;
  }

  CaptureMarks _result(List<_Group> groups) {
    final sorted = sortedBy(groups, (group) => -group.members.length);
    final days = [for (final cell in cells) CaptureDay(cell)];
    final marks = <CaptureMark>[];
    for (final (index, group) in sorted.indexed) {
      for (final member in group.members) {
        days[member.day] = CaptureDay(
          cells[member.day],
          mark: index,
          box: member.box,
          isUnsure: member.isUnsure,
        );
      }
      final typical = sortedBy(
        group.members,
        (member) => member.distance,
      ).first;
      marks.add(
        CaptureMark(
          days: [for (final member in group.members) member.day + 1]..sort(),
          look: MarkLook(
            kind: group.kind,
            color: group.color,
            shape: group.shape,
            ink: group.ink,
          ),
          box: typical.box,
          sample: typical.day + 1,
        ),
      );
    }
    if (groups.isNotEmpty && _tints == null) {
      final members = [for (final group in groups) ...group.members];
      for (final (i, day) in days.indexed) {
        if (day.mark == null && _isCovered(i, members)) {
          days[i] = CaptureDay(day.cell, isUnsure: true);
        }
      }
    }
    return CaptureMarks(days, marks, _page ?? _ground);
  }

  /// Whether something lies where the other days have their mark, such as a
  /// button that floats over the calendar.
  bool _isCovered(int day, List<_Member> members) {
    // One large enough passes for the ground of the cell, but no other cell
    // has that.
    if (_found[day].tint?.color case final color?) {
      final alike = _found.where(
        (cell) => (cell.tint?.color.distanceTo(color) ?? 999) < 30,
      );
      if (alike.length < 3) return true;
    }
    double usual(double Function(CaptureBox box, CaptureCell cell) value) =>
        medianOf([
          for (final member in members) value(member.box, cells[member.day]),
        ]);

    final cell = cells[day];
    final left =
        cell.box.left + usual((box, cell) => box.left - cell.box.left + .0);
    final right =
        cell.box.left + usual((box, cell) => box.right - cell.box.left + .0);
    final top = cell.baseline + usual((box, cell) => box.top - cell.baseline);
    final bottom =
        cell.baseline + usual((box, cell) => box.bottom - cell.baseline);
    return _found[day].patches.any((patch) {
      if (patch.isOnDateLine) return false;
      final wide =
          math.min(right, patch.box.right) - math.max(left, patch.box.left);
      final high =
          math.min(bottom, patch.box.bottom) - math.max(top, patch.box.top);
      if (wide <= 0 || high <= 0) return false;
      return wide * high > (right - left) * (bottom - top) * .3;
    });
  }
}
