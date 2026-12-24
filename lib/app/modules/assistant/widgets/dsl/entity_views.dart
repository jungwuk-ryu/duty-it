import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_actions.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/widgets/event_poster_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// An item in an answer: when it closes, who posts it, what it is, why the
/// assistant picked it, and the ways to open and keep it.
class EntityRow extends StatelessWidget {
  const EntityRow({
    super.key,
    required this.item,
    required this.toast,
    this.note,
    this.compact = false,
  });

  final EntityItem item;
  final ShowToast toast;

  /// Why the assistant picked it.
  final String? note;

  /// One tap opens it, with the bookmark beside it, instead of buttons
  /// under it.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final badge = item.badge;
    final byline = item.byline;
    final facts = item.facts;
    final note = this.note?.trim();
    // One of a kind from a newer server cannot be bookmarked here.
    final bookmarkable = AssistantEntities.kinds.contains(item.kind);
    // The card's texts are read once, as its label, and its buttons each on
    // their own.
    final header = Row(
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Row(
              children: [
                if (badge != null) ...[
                  _Badge(text: badge.text, urgent: badge.urgent),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    byline ?? item.kindLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (compact && bookmarkable) ...[
          const SizedBox(width: 4),
          BookmarkToggle(item: item, toast: toast, size: 36),
        ],
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        SizedBox(height: compact ? 2 : 6),
        ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              if (facts.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  facts.join(' · '),
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.55,
                    color: colors.muted,
                  ),
                ),
              ],
              if (note != null && note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        size: 12,
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        AppUtils.keepWords(note),
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: colors.accentInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _OpenButton(
                  label: item.kind == 'company' ? '병원 정보 열기' : '상세 페이지 열기',
                  onPressed: () => AssistantEntities.open(item, toast: toast),
                ),
              ),
              if (bookmarkable) ...[
                const SizedBox(width: 8),
                BookmarkToggle(item: item, toast: toast),
              ],
            ],
          ),
        ],
      ],
    );
    return Semantics(
      container: true,
      // A small card opens with a tap anywhere on it.
      button: compact,
      label: [
        item.spoken,
        if (note != null && note.isNotEmpty) note,
      ].join(', '),
      child: compact
          ? Pressable(
              onTap: () => AssistantEntities.open(item, toast: toast),
              child: body,
            )
          : body,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.urgent});

  final String text;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: urgent ? colors.accentSurface : colors.fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: urgent ? colors.accent : colors.secondary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _OpenButton extends StatelessWidget {
  const _OpenButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: colors.fill,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_outward_rounded, size: 16, color: colors.text),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An item's bookmark, as it is now, that pops when it changes.
class BookmarkToggle extends StatelessWidget {
  const BookmarkToggle({
    super.key,
    required this.item,
    required this.toast,
    this.size = 44,
  });

  final EntityItem item;
  final ShowToast toast;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    return Obx(() {
      final saved = AssistantEntities.isBookmarked(item);
      final busy =
          AssistantEntities.busy.contains(item.ref.key) ||
          (item.kind == 'company' &&
              CompanyService.ensureRegistered().isBookmarkBusy(item.id));
      final toggle = busy
          ? null
          : () =>
                unawaited(AssistantEntities.toggleBookmark(item, toast: toast));
      return Semantics(
        container: true,
        button: true,
        // Said outright: a switch that does not say it can be used reads as
        // turned off for good.
        enabled: !busy,
        toggled: saved,
        label: saved ? '북마크 해제' : '북마크',
        onTap: toggle,
        excludeSemantics: true,
        child: Material(
          color: saved ? colors.accentSurface : colors.fill,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: toggle,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(saved),
                  tween: Tween(begin: reduced ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 450),
                  builder: (context, t, child) {
                    final scale = t < .5
                        ? .6 + .7 * (t / .5)
                        : 1.3 - .3 * ((t - .5) / .5);
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Icon(
                    saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: size * .45,
                    color: saved ? colors.accent : colors.icon,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Items side by side, scrolled across.
class EntityCarousel extends StatelessWidget {
  const EntityCarousel({super.key, required this.items, required this.toast});

  final List<(EntityItem, String?)> items;
  final ShowToast toast;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      // All as tall as the tallest, so that why the assistant picked one is
      // never cut short, however long or large it is written.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 168),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (item, note)) in items.indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Container(
                  width: 248,
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: EntityRow(
                    item: item,
                    toast: toast,
                    note: note,
                    compact: true,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// An event's poster, which opens the event.
class EntityPoster extends StatelessWidget {
  const EntityPoster({super.key, required this.item});

  final EntityItem item;

  @override
  Widget build(BuildContext context) {
    final url = item.imageUrl;
    if (url == null) return const SizedBox.shrink();
    return Semantics(
      image: true,
      button: true,
      label: '${item.title} 포스터',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Pressable(
            onTap: () => AssistantEntities.open(item),
            child: AspectRatio(
              aspectRatio: 4 / 5,
              child: EventPosterImage(imageUrl: url, radius: 14),
            ),
          ),
        ),
      ),
    );
  }
}
