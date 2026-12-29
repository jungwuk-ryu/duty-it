import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/host_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_line.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/event_poster_image.dart';
import 'package:flutter/material.dart';

/// The same compact event presentation used by the web's mobile list.
class EventTile extends StatelessWidget {
  final Event event;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;
  final Object? posterHeroTag;

  /// How it goes with the duties of whoever looks at it, if they have any.
  final EventFit? fit;

  const EventTile({
    super.key,
    required this.event,
    required this.onTap,
    required this.onBookmarkTap,
    this.posterHeroTag,
    this.fit,
  });

  @override
  Widget build(BuildContext context) {
    final category = compactEventTypeName(event.typeName);
    final start = event.startAt;
    final daysUntilStart = start == null
        ? null
        : AppUtils.daysUntilKstDate(start);
    final lastDay = event.finishesAt;
    final ended = lastDay != null && AppUtils.daysUntilKstDate(lastDay) < 0;
    final host = event.host.knownName;

    return Semantics(
      button: true,
      explicitChildNodes: true,
      label: [
        category,
        event.title,
        ?host,
        ?EventFitLine.wordsOf(fit),
      ].join(', '),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  EventPosterImage(
                    imageUrl: event.thumbnail,
                    heroTag: posterHeroTag,
                  ),
                  if (ended)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ColoredBox(
                        color: const Color(0x88000000),
                        child: Center(
                          child: Text(
                            '종료된 행사',
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(top: 0, right: 0, child: _bookmarkButton(context)),
                ],
              ),
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Flexible(
                  child: Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (daysUntilStart != null &&
                    daysUntilStart >= 0 &&
                    !ended) ...[
                  const SizedBox(width: 7),
                  Container(width: 1, height: 12, color: context.colors.border),
                  const SizedBox(width: 7),
                  Text(
                    daysUntilStart == 0 ? 'D-day' : 'D-$daysUntilStart',
                    style: TextStyle(
                      color: context.colors.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 9),
            Text(
              event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
            if (host != null) ...[
              const SizedBox(height: 7),
              Text(
                host,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.colors.muted, fontSize: 12),
              ),
            ],
            if (fit case final fit? when EventFitLine.wordsOf(fit) != null) ...[
              const SizedBox(height: 9),
              EventFitLine(fit),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bookmarkButton(BuildContext context) {
    return IconButton(
      tooltip: event.isBookmarked ? '북마크 해제' : '북마크 저장',
      onPressed: onBookmarkTap,
      iconSize: 32,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        padding: const EdgeInsets.all(8),
        backgroundColor: AppColors.transparent,
        overlayColor: Colors.white.withAlpha(72),
        shape: const CircleBorder(),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: DuitGlass(
        radius: 16,
        style: DuitGlassStyle.compact,
        showShadow: false,
        child: SizedBox.square(
          dimension: 32,
          child: Icon(
            event.isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            color: event.isBookmarked
                ? context.colors.accent
                : context.colors.secondaryText,
            size: 18,
          ),
        ),
      ),
    );
  }
}
