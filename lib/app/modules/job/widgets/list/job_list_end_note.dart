import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:flutter/widgets.dart';

/// A list kept to some shifts has left out postings that do not tell theirs,
/// which only its end can say without being in the way.
class JobListEndNote extends StatelessWidget {
  const JobListEndNote({super.key, required this.filter});

  final JobFilter filter;

  @override
  Widget build(BuildContext context) => filter.shifts.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(
            ListingTile.inset,
            20,
            ListingTile.inset,
            8,
          ),
          child: Text(
            '근무 시간을 알 수 있는 공고만 보여드렸어요.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        );
}
