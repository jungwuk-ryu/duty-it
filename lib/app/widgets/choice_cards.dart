import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One of [ChoiceCards].
class Choice<T> {
  const Choice({
    required this.value,
    required this.title,
    this.note,
    this.icon,
  });

  final T value;
  final String title;
  final IconData? icon;

  /// What people know it by, if not by its title.
  final String? note;
}

/// Kinds to pick any number of, or with [isExclusive] one of, each with the
/// names people know, two to a row where there is room.
class ChoiceCards<T> extends StatelessWidget {
  const ChoiceCards({
    super.key,
    required this.choices,
    required this.picked,
    required this.onTap,
    this.isExclusive = false,
  });

  final List<Choice<T>> choices;
  final Set<T> picked;
  final ValueChanged<T> onTap;
  final bool isExclusive;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final cards = [
        for (final choice in choices)
          _Card(
            title: choice.title,
            note: choice.note,
            icon: choice.icon,
            isPicked: picked.contains(choice.value),
            isExclusive: isExclusive,
            onTap: () {
              HapticFeedback.selectionClick();
              onTap(choice.value);
            },
          ),
      ];
      final fitsTwo =
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(280);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _gap,
        children: fitsTwo
            ? [
                for (var i = 0; i < cards.length; i += 2)
                  if (i + 1 == cards.length)
                    cards[i]
                  else
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: _gap,
                        children: [
                          Expanded(child: cards[i]),
                          Expanded(child: cards[i + 1]),
                        ],
                      ),
                    ),
              ]
            : cards,
      );
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.note,
    required this.icon,
    required this.isPicked,
    required this.isExclusive,
    required this.onTap,
  });

  final String title;
  final String? note;
  final IconData? icon;
  final bool isPicked;
  final bool isExclusive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(14);
    final note = this.note;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            style: TextStyle(
              color: isPicked ? colors.accent : colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              height: 1.4,
            ),
          ),
        ),
        if (note != null)
          Text(
            AppUtils.keepWords(note),
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 12.5,
              letterSpacing: -.2,
              height: 1.45,
            ),
          ),
      ],
    );
    final card = Semantics(
      label: [title, ?note].join(', '),
      button: true,
      selected: isExclusive ? null : isPicked,
      excludeSemantics: true,
      onTap: onTap,
      child: AnimatedContainer(
        duration: DuoMotion.durationOf(context) == Duration.zero
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isPicked ? colors.accentSurface : colors.mutedSurface,
          borderRadius: radius,
          border: Border.all(
            color: isPicked ? colors.accent : colors.mutedSurface,
            width: 1.5,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .05),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 13),
              child: icon == null
                  ? words
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Icon(
                          icon,
                          size: 22,
                          color: isPicked ? colors.accent : colors.icon,
                        ),
                        words,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    return isExclusive ? RadioSemantics(isChosen: isPicked, child: card) : card;
  }
}
