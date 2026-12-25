import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/widgets/listing_card.dart';
import 'package:flutter/material.dart';

/// Shared card for volunteer programs in the feed, bookmarks and an
/// organization's page.
class VolunteerProgramTile extends StatelessWidget {
  const VolunteerProgramTile({
    super.key,
    required this.program,
    required this.onTap,
    required this.onBookmarkTap,
  });

  final VolunteerProgram program;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  @override
  Widget build(BuildContext context) {
    final status = VolunteerText.status(program);
    return ListingCard(
      label: status,
      labelHighlighted: VolunteerText.isCountingDown(status),
      subtitle: program.organization.name,
      title: program.title,
      description: program.summary,
      facts: VolunteerText.facts(program),
      chips: VolunteerText.chips(program),
      isBookmarked: program.isBookmarked,
      onTap: onTap,
      onBookmarkTap: onBookmarkTap,
    );
  }
}
