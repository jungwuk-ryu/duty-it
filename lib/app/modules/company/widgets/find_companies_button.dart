import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A small way into the company search, beside a list's title.
class FindCompaniesButton extends StatelessWidget {
  const FindCompaniesButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    void open() => Get.toNamed(Routes.COMPANIES);
    return Semantics(
      button: true,
      label: '병원 찾기',
      onTap: open,
      excludeSemantics: true,
      child: Material(
        color: colors.mutedSurface,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 13, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.apartment_rounded, size: 17, color: colors.text),
                  const SizedBox(width: 5),
                  Text(
                    '병원 찾기',
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
