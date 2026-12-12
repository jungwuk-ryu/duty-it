import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/modules/company/widgets/company_avatar.dart';
import 'package:duty_it/app/modules/company/widgets/company_buttons.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A company in a list: its mark and name, what it does and where, how many
/// postings it has open, and its bookmark.
class CompanyTile extends StatelessWidget {
  const CompanyTile({
    super.key,
    required this.company,
    required this.onTap,
    this.query = '',
    this.rank,
  });

  final Company company;
  final VoidCallback onTap;

  /// The search that found it, marked in its name.
  final String query;

  /// Its place among the companies hiring most, when the list ranks them.
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final meta = CompanyText.meta(company);
    final service = CompanyService.ensureRegistered();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CompanyAvatar(name: company.name, size: 48),
                    if (rank case final rank? when rank <= 3)
                      Positioned(left: -6, top: -6, child: _RankBadge(rank)),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HighlightedName(
                        name: company.name.isEmpty ? '회사명 없음' : company.name,
                        query: query,
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Obx(
                        () => _Badges(
                          openings: company.activeJobPostingCount,
                          alert: service.hasAlert(company.id),
                        ),
                      ),
                    ],
                  ),
                ),
                CompanyBookmarkIconButton(company: company),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HighlightedName extends StatelessWidget {
  const _HighlightedName({required this.name, required this.query});

  final String name;
  final String query;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      color: colors.text,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      height: 1.35,
      letterSpacing: -.2,
    );
    final range = _match(name, query);
    return Text.rich(
      range == null
          ? TextSpan(text: name)
          : TextSpan(
              children: [
                TextSpan(text: name.substring(0, range.start)),
                TextSpan(
                  text: name.substring(range.start, range.end),
                  style: TextStyle(color: colors.accent),
                ),
                TextSpan(text: name.substring(range.end)),
              ],
            ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  /// Where [query] is in [name], ignoring case and spaces as the search does.
  static ({int start, int end})? _match(String name, String query) {
    final letters = query.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (letters.isEmpty) return null;
    final lower = name.toLowerCase();
    for (var start = 0; start < lower.length; start++) {
      var i = start;
      var j = 0;
      while (i < lower.length && j < letters.length) {
        if (lower[i] == ' ') {
          if (i == start) break;
          i++;
          continue;
        }
        if (lower[i] != letters[j]) break;
        i++;
        j++;
      }
      if (j == letters.length) return (start: start, end: i);
    }
    return null;
  }
}

class _Badges extends StatelessWidget {
  const _Badges({required this.openings, required this.alert});

  final int? openings;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hiring = (openings ?? 0) > 0;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (openings != null)
          _Badge(
            text: hiring ? '채용 중 ${CompanyText.count(openings!)}' : '지금은 공고 없음',
            color: hiring ? colors.accent : colors.muted,
            background: hiring ? colors.accentSurface : colors.mutedSurface,
            dot: hiring,
          ),
        if (alert)
          _Badge(
            text: '알림',
            icon: Icons.notifications_active_rounded,
            color: colors.positive,
            background: colors.positive.withValues(alpha: .12),
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.color,
    required this.background,
    this.icon,
    this.dot = false,
  });

  final String text;
  final Color color;
  final Color background;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.rank);

  final int rank;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.accent,
        shape: BoxShape.circle,
        border: Border.all(color: colors.surface, width: 2),
      ),
      child: Text(
        '$rank',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: colors.canvas,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}
