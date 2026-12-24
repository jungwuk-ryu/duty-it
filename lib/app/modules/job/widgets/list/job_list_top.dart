import 'dart:math' as math;

import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/job/widgets/job_header.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_career_question.dart';
import 'package:duty_it/app/modules/job/widgets/list/new_nurse_board.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/widgets.dart';

/// What comes above the list: its conditions, and the hospitals recruiting
/// new nurses. Where there is room, as on either side of a fold, the two are
/// side by side.
class JobListTop extends StatelessWidget {
  const JobListTop({
    super.key,
    required this.controller,
    required this.recruitments,
  });

  final JobViewController controller;
  final NewNurseJobsController recruitments;

  static const double _margin = 16;
  static const double _gap = 24;
  static const double _narrowestPane = 300;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final layout = DuoLayoutData.of(context);
      final fold = layout.verticalFold;
      final gap = fold == null ? _gap : fold.width + _margin * 2;
      final left = fold == null
          ? (width - gap) / 2
          : math.min(
              math.max(
                0.0,
                fold.left - layout.contentBounds.left - 2 * _margin,
              ),
              math.max(0.0, width - gap),
            );
      final right = width - left - gap;
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(14) / 14,
      );
      final isSideBySide = math.min(left, right) >= _narrowestPane * scale;
      // A page that cannot use both sides of a fold keeps to the first.
      final single = fold == null ? width : left;

      // The same children either way, so a turn of the phone keeps what is
      // being typed.
      return Flex(
        direction: isSideBySide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: isSideBySide ? left : single,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                JobHeader(controller: controller),
                JobCareerQuestion(controller: controller),
              ],
            ),
          ),
          SizedBox(width: isSideBySide ? gap : 0),
          SizedBox(
            width: isSideBySide ? right : single,
            child: NewNurseBoard(
              controller: controller,
              recruitments: recruitments,
              isShort: isSideBySide,
            ),
          ),
        ],
      );
    },
  );
}
