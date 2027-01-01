import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:flutter/widgets.dart';

/// What the list below holds, with a line on what is not plain to see.
class ListHeading extends StatelessWidget {
  const ListHeading({super.key, required this.title, this.note, this.trailing});

  final String title;
  final String? note;

  /// Something to do about it, at the end of its first line.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final heading = Semantics(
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
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing case final trailing?)
          // The two share a line however large the text is set.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.7,
            child: Row(
              spacing: 12,
              children: [
                Expanded(child: heading),
                trailing,
              ],
            ),
          )
        else
          heading,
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
  const ListGroupHeader(this.label, {super.key, this.note, this.aside});

  final String label;

  /// What to know about all of them.
  final String? note;

  /// A quiet word on the whole list, beside its first group.
  final String? aside;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = Semantics(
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
    );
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
            if (aside case final aside?)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  name,
                  Text(
                    aside,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              )
            else
              name,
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
