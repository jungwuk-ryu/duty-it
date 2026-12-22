import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/modules/company/widgets/company_avatar.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The company behind a posting, as a way to its page: who else it is
/// hiring, and where to bookmark it or turn on its alerts.
class CompanyLinkRow extends StatelessWidget {
  const CompanyLinkRow({
    super.key,
    required this.company,
    required this.about,
    required this.onTap,
  });

  final Company company;

  /// What kind of place it is, in a few words. May be empty.
  final String about;

  /// Null for a company without a page.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasPage = onTap != null;
    final about = this.about.isEmpty && hasPage
        ? '회사 정보 · 다른 채용 공고 보기'
        : this.about;
    final row = Row(
      children: [
        CompanyAvatar(name: company.name, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      company.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (hasPage) _Bookmarked(company: company),
                ],
              ),
              if (about.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  about,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasPage) ...[
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, size: 22, color: colors.icon),
        ],
      ],
    );
    if (!hasPage) return row;
    return Semantics(
      button: true,
      label: '${company.name} 회사 정보 보기',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: row,
          ),
        ),
      ),
    );
  }
}

class _Bookmarked extends StatelessWidget {
  const _Bookmarked({required this.company});

  final Company company;

  @override
  Widget build(BuildContext context) {
    final service = CompanyService.ensureRegistered();
    return Obx(
      () => service.isBookmarked(company)
          ? Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                Icons.bookmark_rounded,
                size: 16,
                color: context.colors.accent,
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
