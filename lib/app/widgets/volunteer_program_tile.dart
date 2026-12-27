import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:duty_it/app/widgets/volunteer_week_cell.dart';
import 'package:flutter/material.dart';

/// A line of the volunteer list, of saved programs and of an organization's:
/// the days it runs on, and what one does there beside them.
class VolunteerProgramTile extends StatelessWidget {
  const VolunteerProgramTile({
    super.key,
    required this.program,
    required this.onTap,
    required this.onBookmarkTap,
    this.freeTime = const VolunteerFreeTime(),
    this.leadsWithTitle = false,
    this.showsOrganization = true,
  });

  final VolunteerProgram program;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  /// When the person is free, which the days it runs on are marked for.
  final VolunteerFreeTime freeTime;

  /// On where a search found it by its title, for the words to be in sight.
  final bool leadsWithTitle;

  /// Off where every line is the same organization's.
  final bool showsOrganization;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final listing = VolunteerListing.of(program);
    final lead = leadsWithTitle ? listing.title : listing.intro;
    final organization = showsOrganization ? listing.organization : '';
    final rhythm = listing.spokenRhythm;
    final facts = listing.facts;

    return ListingTile(
      when: VolunteerWeekCell(listing: listing, freeTime: freeTime),
      whenWidth: VolunteerWeekCell.widthOf(context),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListingLead(
            lead,
            // Long enough for a whole sentence on a narrow screen.
            maxLines: 4,
            color: listing.isClosed ? colors.muted : null,
          ),
          if (organization.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              organization,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 4),
          ListingFacts(facts),
        ],
      ),
      spoken: [
        lead,
        if (organization.isNotEmpty) organization,
        if (rhythm.isNotEmpty) rhythm,
        for (final (text, _) in facts) text,
      ].join(', '),
      isBookmarked: program.isBookmarked,
      onTap: onTap,
      onBookmarkTap: onBookmarkTap,
    );
  }
}

/// Lines of programs about to load.
class VolunteerProgramTilesLoading extends StatelessWidget {
  const VolunteerProgramTilesLoading({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) => ListingTilesLoading(
    label: '봉사를 불러오고 있어요',
    whenWidth: VolunteerWeekCell.widthOf(context),
    count: count,
  );
}
