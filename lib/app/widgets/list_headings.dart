import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:flutter/widgets.dart';

/// What the list below holds, with a line on what is not plain to see.
class ListHeading extends StatelessWidget {
  const ListHeading({super.key, required this.title, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            AppUtils.keepWords(title),
            semanticsLabel: title,
            style: TextStyle(
              color: colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.4,
              height: 1.4,
            ),
          ),
        ),
        if (note case final note?)
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
          ),
      ],
    );
  }
}

/// What a stretch of a sorted list has in common: the day its postings came
/// in, or how soon they close.
class ListGroupHeader extends StatelessWidget {
  const ListGroupHeader(this.label, {super.key, this.note});

  final String label;

  /// What to know about all of them.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // On its own, or it is read out as a part of the line below it.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ListingTile.inset,
          20,
          ListingTile.inset,
          2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                label,
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
            if (note case final note?)
              Text(
                AppUtils.keepWords(note),
                semanticsLabel: note,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
