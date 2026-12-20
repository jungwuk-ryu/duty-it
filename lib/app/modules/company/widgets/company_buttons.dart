import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/widgets/toggle_action_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The bookmark of a company in a row: an outline that fills in the brand
/// color, with a small pop, when it is saved.
class CompanyBookmarkIconButton extends StatelessWidget {
  const CompanyBookmarkIconButton({
    super.key,
    required this.company,
    this.offerAlert = true,
  });

  final Company company;
  final bool offerAlert;

  @override
  Widget build(BuildContext context) {
    final service = CompanyService.ensureRegistered();
    return Obx(() {
      final saved = service.isBookmarked(company);
      return IconButton(
        tooltip: saved ? '회사 북마크 해제' : '회사 북마크',
        onPressed: () =>
            unawaited(service.toggleBookmark(company, offerAlert: offerAlert)),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: IconPop(
          on: saved,
          child: Icon(
            saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            key: ValueKey(saved),
            size: 24,
            color: saved ? context.colors.accent : context.colors.muted,
          ),
        ),
      );
    });
  }
}
