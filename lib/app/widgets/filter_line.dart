import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/adaptive_filter_row.dart';
import 'package:flutter/material.dart';

/// What a list is kept to and its order, on one line. Filters there is no room
/// for run on under its edge; large text has them wrap instead.
class FilterLine extends StatelessWidget {
  const FilterLine({super.key, required this.filters, this.sort});

  final List<Widget> filters;
  final Widget? sort;

  static const _gap = 8.0;
  static const _fade = 20.0;

  @override
  Widget build(BuildContext context) {
    if (filters.isEmpty && sort == null) return const SizedBox.shrink();
    if (MediaQuery.textScalerOf(context).scale(14) > 18) {
      return AdaptiveFilterRow(children: [...filters, ?sort]);
    }
    final canvas = context.colors.canvas;
    return Row(
      children: [
        Expanded(
          child: Stack(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: _fade),
                child: Row(spacing: _gap, children: filters),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: _fade,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [canvas.withValues(alpha: 0), canvas],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ?sort,
      ],
    );
  }
}
