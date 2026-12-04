import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:flutter/material.dart';

/// The account summary that opens settings: the member's monogram and name,
/// or an invitation to sign in for guests.
class SettingsProfileCard extends StatelessWidget {
  const SettingsProfileCard({
    super.key,
    required this.signedIn,
    this.name,
    this.email,
    required this.onTap,
  });

  final bool signedIn;
  final String? name;
  final String? email;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final trimmed = name?.trim();
    final displayName = trimmed == null || trimmed.isEmpty ? null : trimmed;
    final title = signedIn ? displayName ?? '내 계정' : '로그인이 필요해요';
    final subtitle = signedIn
        ? email ?? '계정 정보를 관리해요'
        : '로그인하면 맞춤 알림을 받을 수 있어요';

    return SettingsCard(
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: SettingsInkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
              child: Row(
                children: [
                  _Monogram(name: signedIn ? displayName : null),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.4,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SettingsChevron(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A brand-red disc with the member's initial; a neutral person for guests.
class _Monogram extends StatelessWidget {
  const _Monogram({this.name});

  static const _size = 56.0;

  final String? name;

  @override
  Widget build(BuildContext context) {
    final initial = name?.characters.first;
    if (initial == null) {
      return Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          color: context.colors.mutedSurface,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.person_rounded,
          size: 30,
          color: context.colors.disabled,
        ),
      );
    }

    return Container(
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE2655B), AppColors.main],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.main.withValues(alpha: .28),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ExcludeSemantics(
        child: Text(
          initial.toUpperCase(),
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}
