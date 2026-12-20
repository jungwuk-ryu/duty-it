import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/info_chip_wrap.dart';
import 'package:flutter/material.dart';

/// A text card in a list of postings: when it closes, who posts it and
/// what it is, with a bookmark.
class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.label,
    required this.subtitle,
    required this.title,
    required this.isBookmarked,
    required this.onTap,
    required this.onBookmarkTap,
    this.labelHighlighted = false,
    this.labelTrailing,
    this.description,
    this.facts = const [],
    this.chips = const [],
  });

  /// Its deadline or state, above the poster's name.
  final String label;

  /// Draws [label] in the accent color, as for a deadline that counts down.
  final bool labelHighlighted;

  /// A small badge beside [label], such as how far away it is.
  final Widget? labelTrailing;
  final String subtitle;
  final String title;

  /// A line about what it is, under the title.
  final String? description;
  final List<String> facts;
  final List<String> chips;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  @override
  Widget build(BuildContext context) {
    final description = this.description;
    final labelTrailing = this.labelTrailing;
    final labelText = Text(
      label,
      style: TextStyle(
        color: labelHighlighted ? context.colors.accent : context.colors.muted,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: context.colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: context.colors.border),
          borderRadius: BorderRadius.circular(11),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (labelTrailing == null)
                            labelText
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [labelText, labelTrailing],
                            ),
                          const SizedBox(height: 10),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: isBookmarked ? '북마크 해제' : '북마크 저장',
                      onPressed: onBookmarkTap,
                      icon: Icon(
                        isBookmarked
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 21,
                        color: isBookmarked
                            ? context.colors.accent
                            : context.colors.muted,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.colors.text,
                    fontSize: 17,
                    height: 1.45,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.secondaryText,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    facts.join('  ·  '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.muted,
                      fontSize: 12,
                      height: 1.55,
                    ),
                  ),
                ],
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  InfoChipWrap(chips: chips),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
