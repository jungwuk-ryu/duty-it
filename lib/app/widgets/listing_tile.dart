import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/widgets/skeleton_box.dart';
import 'package:flutter/material.dart';

/// A line of a list of postings, read the way a roster is: when it is down
/// the left, what it is beside that, and a bookmark of its own.
class ListingTile extends StatelessWidget {
  const ListingTile({
    super.key,
    required this.when,
    required this.whenWidth,
    required this.details,
    required this.spoken,
    required this.isBookmarked,
    required this.onTap,
    required this.onBookmarkTap,
  });

  final Widget when;
  final double whenWidth;
  final Widget details;

  /// The line as it is read out.
  final String spoken;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  /// How far the line reaches past its text on either side, for a list to
  /// take off its own margin.
  static const double inset = 12;

  static const double _bookmarkSize = 44;

  /// With larger text the left goes above the rest, which needs the width.
  bool _stacks(BuildContext context, double width) =>
      width < whenWidth + MediaQuery.textScalerOf(context).scale(170);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Stack(
      children: [
        Semantics(
          // Not one with a header above it, which would be read after it.
          container: true,
          button: true,
          label: spoken,
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: inset),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: LayoutBuilder(
                    builder: (context, constraints) =>
                        _stacks(context, constraints.maxWidth)
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 12,
                            children: [when, details],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 14,
                            children: [
                              when,
                              Expanded(child: details),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 0,
          child: IconButton(
            tooltip: isBookmarked ? '북마크 해제' : '북마크 저장',
            onPressed: onBookmarkTap,
            icon: Icon(
              isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 21,
              color: isBookmarked ? colors.accent : colors.muted,
            ),
            constraints: const BoxConstraints.tightFor(
              width: _bookmarkSize,
              height: _bookmarkSize,
            ),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

/// What a [ListingTile] leads with, clear of the bookmark.
class ListingLead extends StatelessWidget {
  const ListingLead(this.text, {super.key, this.maxLines = 2, this.color});

  final String text;
  final int maxLines;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      right: ListingTile._bookmarkSize - ListingTile.inset,
    ),
    child: Text(
      maxLines == 1 ? text : AppUtils.keepWords(text),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color ?? context.colors.text,
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -.2,
        height: 1.4,
      ),
    ),
  );
}

/// The short facts a [ListingTile] ends with, in a row.
class ListingFacts extends StatelessWidget {
  const ListingFacts(this.facts, {super.key, this.leading});

  final List<ListingLabel> facts;

  /// Goes before the first, such as how far away it is.
  final Widget? leading;

  /// The dot stays with the fact before it, so a line starts with a fact.
  static const _between = '\u00A0· ';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          if (leading case final leading?) ...[
            WidgetSpan(alignment: PlaceholderAlignment.middle, child: leading),
            if (facts.isNotEmpty) const TextSpan(text: _between),
          ],
          for (final (index, (text, tone)) in facts.indexed) ...[
            if (index > 0) const TextSpan(text: _between),
            TextSpan(
              text: AppUtils.keepWhole(text),
              style: switch (tone) {
                ListingTone.open => TextStyle(
                  color: colors.positive,
                  fontWeight: FontWeight.w600,
                ),
                ListingTone.urgent => TextStyle(
                  color: colors.accent,
                  fontWeight: FontWeight.w600,
                ),
                ListingTone.unsure => TextStyle(color: colors.text),
                ListingTone.plain || ListingTone.missing => null,
              },
            ),
          ],
        ],
      ),
      style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.5),
    );
  }
}

/// Lines of a list about to load.
class ListingTilesLoading extends StatelessWidget {
  const ListingTilesLoading({
    super.key,
    required this.label,
    required this.whenWidth,
    this.count = 5,
  });

  /// What is loading, for a screen reader.
  final String label;
  final double whenWidth;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Column(
      children: [
        for (var index = 0; index < count; index++)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ListingTile.inset,
              vertical: 18,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                SkeletonBox(height: 23, width: whenWidth, radius: 6),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 9,
                    children: [
                      SkeletonBox(height: 18, width: 130),
                      SkeletonBox(height: 15),
                      SkeletonBox(height: 15, width: 160),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
