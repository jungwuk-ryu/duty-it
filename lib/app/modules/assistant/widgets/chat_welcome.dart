import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_orb.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:flutter/material.dart';

/// Where the chat was opened from, as the welcome says it.
class ChatOrigin {
  const ChatOrigin({required this.icon, required this.text});

  final IconData icon;
  final String text;
}

/// The chat before anything is asked: who the assistant is, where it was
/// opened from, and questions to start with.
class ChatWelcome extends StatelessWidget {
  const ChatWelcome({
    super.key,
    required this.suggestions,
    required this.onAsk,
    this.countsDuties = false,
    this.origin,
    this.notice,
    this.padding = EdgeInsets.zero,
    this.animate = true,
  });

  /// What the server offers when it has said nothing yet.
  static const fallbackSuggestions = [
    AssistantSuggestion(label: '신규 간호사 공고', text: '서울 신규 간호사 채용 공고 마감 순으로 보여줘'),
    AssistantSuggestion(label: '이번 달 행사', text: '이번 달 간호 학술대회랑 세미나 알려줘'),
    AssistantSuggestion(label: '수액 계산기', text: '수액 주입 속도 계산기 만들어줘'),
    AssistantSuggestion(label: '국시 퀴즈', text: '간호 국가고시 대비 O/X 퀴즈 10문제 내줘'),
  ];

  final List<AssistantSuggestion> suggestions;
  final void Function(String text) onAsk;

  /// The user has a roster to ask about.
  final bool countsDuties;
  final ChatOrigin? origin;

  /// A note above the mark, such as that earlier questions did not load.
  final Widget? notice;
  final EdgeInsets padding;

  /// Things arrive one after another, as when the chat opens.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final items = suggestions.isEmpty ? fallbackSuggestions : suggestions;
    // One after another: the title, the line under it, where the chat was
    // opened from, each question, and the note at the end.
    Widget arrive(int order, Widget child, {double rise = 18}) => Arrive(
      play: animate,
      delay: Duration(milliseconds: 420 + 60 * order),
      duration: const Duration(milliseconds: 800),
      rise: rise,
      child: child,
    );

    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final pair = [items[i], if (i + 1 < items.length) items[i + 1]];
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // A question left on its own takes the whole row.
            children: [
              for (var j = 0; j < pair.length; j++) ...[
                if (j > 0) const SizedBox(width: 10),
                Expanded(
                  child: arrive(
                    3 + i + j,
                    _SuggestionCard(
                      suggestion: pair[j],
                      onTap: () => onAsk(pair[j].text),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: padding.add(const EdgeInsets.symmetric(horizontal: 20)),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            children: [
              if (notice != null) ...[notice!, const SizedBox(height: 20)],
              // The mark's own box leaves room for the orb's halo.
              SizedBox(
                width: 88,
                height: 84,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxWidth: 104,
                  maxHeight: 100,
                  child: AssistantMark(animate: animate),
                ),
              ),
              const SizedBox(height: 24),
              arrive(
                0,
                Semantics(
                  header: true,
                  child: Text(
                    '무엇을 도와드릴까요?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.65,
                      color: colors.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              arrive(
                1,
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Text(
                    AppUtils.keepWords(
                      countsDuties
                          ? '근무표를 세고, 채용과 행사를 찾고, 계산기나 퀴즈도 바로 만들어 드려요.'
                          : '채용·행사·봉사 정보를 찾고, 계산기나 퀴즈도 바로 만들어 드려요.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: colors.secondary,
                    ),
                  ),
                ),
              ),
              if (origin case final origin?) ...[
                const SizedBox(height: 16),
                arrive(2, _OriginChip(origin: origin)),
              ],
              const SizedBox(height: 26),
              Semantics(
                container: true,
                label: '추천 질문',
                explicitChildNodes: true,
                child: Column(children: rows),
              ),
              const SizedBox(height: 18),
              arrive(
                3 + items.length,
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 13,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        AppUtils.keepWords('대화는 나만 볼 수 있고, 하나로 계속 이어져요'),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: colors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                rise: 10,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OriginChip extends StatelessWidget {
  const _OriginChip({required this.origin});

  final ChatOrigin origin;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(origin.icon, size: 14, color: colors.secondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              origin.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A question to start with, as a card.
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.suggestion, required this.onTap});

  final AssistantSuggestion suggestion;
  final VoidCallback onTap;

  /// An icon and its colors for what the question is about.
  static (Widget icon, Color surface) _look(
    AssistantSuggestion suggestion,
    AssistantColors colors,
  ) {
    final words = '${suggestion.label} ${suggestion.text}';
    bool has(List<String> any) => any.any(words.contains);
    final (info, infoSurface) = colors.tone('info');
    Widget icon(IconData data, Color color) =>
        Icon(data, size: 18, color: color);
    if (has(['퀴즈', 'O/X'])) {
      return (_OxIcon(color: colors.accentInk), colors.pinkSurface);
    }
    if (has(['수액'])) {
      return (
        icon(Icons.water_drop_outlined, colors.success),
        colors.successSurface,
      );
    }
    if (has(['계산'])) {
      return (
        icon(Icons.calculate_outlined, colors.success),
        colors.successSurface,
      );
    }
    // Postings are about nights and days off, too.
    if (!has(['공고', '채용'])) {
      if (has(['나이트'])) {
        return (icon(Icons.nightlight_outlined, info), infoSurface);
      }
      if (has(['오프', '쉬는', '쉬어', '연차'])) {
        return (
          icon(Icons.weekend_outlined, colors.success),
          colors.successSurface,
        );
      }
      if (has(['근무'])) {
        return (
          icon(Icons.calendar_month_outlined, colors.accent),
          colors.accentSurface,
        );
      }
    }
    if (has(['알림'])) {
      final (ink, surface) = colors.tone('warning');
      return (icon(Icons.notifications_none_rounded, ink), surface);
    }
    if (has(['북마크', '마감'])) {
      return (
        icon(Icons.bookmark_border_rounded, colors.accent),
        colors.accentSurface,
      );
    }
    if (has(['봉사'])) {
      return (
        icon(Icons.volunteer_activism_outlined, colors.success),
        colors.successSurface,
      );
    }
    if (has(['병원'])) {
      return (icon(Icons.apartment_rounded, info), infoSurface);
    }
    if (has(['행사', '세미나', '학술'])) {
      return (icon(Icons.event_outlined, info), infoSurface);
    }
    if (has(['공고', '채용', '지원'])) {
      return (
        icon(Icons.work_outline_rounded, colors.accent),
        colors.accentSurface,
      );
    }
    if (has(['정리', '요약', '핵심'])) {
      return (icon(Icons.notes_rounded, info), infoSurface);
    }
    return (
      icon(Icons.auto_awesome_outlined, colors.accent),
      colors.accentSurface,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final (icon, surface) = _look(suggestion, colors);
    return Semantics(
      button: true,
      label: suggestion.label,
      hint: suggestion.text,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: icon,
                ),
                const SizedBox(height: 10),
                Text(
                  AppUtils.keepWords(suggestion.label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                if (suggestion.text != suggestion.label) ...[
                  const SizedBox(height: 6),
                  Text(
                    AppUtils.keepWords(suggestion.text),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: colors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An O and an X, for true-or-false quizzes.
class _OxIcon extends StatelessWidget {
  const _OxIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(18), painter: _OxPainter(color));
}

class _OxPainter extends CustomPainter {
  const _OxPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * unit
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(7.5 * unit, 12 * unit), 3.6 * unit, paint);
    canvas.drawLine(
      Offset(14.5 * unit, 8.4 * unit),
      Offset(20.5 * unit, 15.6 * unit),
      paint,
    );
    canvas.drawLine(
      Offset(20.5 * unit, 8.4 * unit),
      Offset(14.5 * unit, 15.6 * unit),
      paint,
    );
  }

  @override
  bool shouldRepaint(_OxPainter oldDelegate) => oldDelegate.color != color;
}
