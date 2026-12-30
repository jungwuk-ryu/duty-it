import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_memory_controller.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widgets/arrive.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_confirm.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_orb.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_chrome.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/assistant/widgets/utf16_limit.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What the assistant remembers about the user, each of which the user can
/// change or take away, and whether it uses them at all.
class AssistantMemoryView extends StatefulWidget {
  const AssistantMemoryView({super.key});

  @override
  State<AssistantMemoryView> createState() => _AssistantMemoryViewState();
}

class _AssistantMemoryViewState extends State<AssistantMemoryView> {
  final AssistantService _service = AssistantService.ensureRegistered();
  late final AssistantMemoryController _memory = AssistantMemoryController(
    backend: _service.backend,
    seenAt: _service.memoriesSeenAt,
    onSeen: _service.markMemoriesSeen,
  );
  final _toastKey = GlobalKey<ChatToastHostState>();
  StreamSubscription<MemoryNotice>? _notices;
  Worker? _accountWorker;

  /// The server is about to forget the conversation.
  bool _isForgetting = false;

  @override
  void initState() {
    super.initState();
    _memory.onStart();
    _notices = _memory.notices.listen(_onNotice);
    unawaited(_memory.reload());
    // What is left of today's questions, if it was read a while ago.
    unawaited(_service.refreshStatus());
    // Another account's memories are not this one's: the page closes, with
    // what it asks above it.
    final account = _service.account.value;
    _accountWorker = ever<String?>(_service.account, (now) {
      if (now == account || !mounted) return;
      final page = ModalRoute.of(context);
      Navigator.of(context)
        ..popUntil((route) => route == page || route.isFirst)
        ..maybePop();
    });
  }

  @override
  void dispose() {
    _accountWorker?.dispose();
    unawaited(_notices?.cancel());
    _memory.onDelete();
    super.dispose();
  }

  void _onNotice(MemoryNotice notice) {
    if (!mounted) return;
    final undoId = notice.undoId;
    _toastKey.currentState?.show(
      notice.message,
      done: notice.done,
      action: undoId == null ? null : '되돌리기',
      onAction: undoId == null ? null : () => _memory.undoRemoval(undoId),
    );
  }

  Future<void> _confirmClear() async {
    final clear = await showAssistantConfirm(
      context,
      icon: Icons.delete_outline_rounded,
      title: '기억을 모두 지울까요?',
      message: '지운 기억은 되돌릴 수 없어요. 대화 내용은 그대로 남아요.',
      confirmLabel: '모두 지우기',
    );
    if (clear && mounted) unawaited(_memory.clearAll());
  }

  Future<void> _setDutyAccess(bool isAllowed) async {
    final isTaken = await _service.setDutyAccess(isAllowed);
    if (!mounted) return;
    _toastKey.currentState?.show(
      !isTaken
          ? '근무표 읽기를 바꾸지 못했어요. 다시 시도해 주세요.'
          : isAllowed
          ? '이제 근무표를 읽고 답해요'
          : '이제 근무표를 읽지 않아요',
      done: isTaken,
    );
  }

  Future<void> _forgetConversation() async {
    final chat = _service.chat;
    if (chat == null) return;
    if (chat.isEmpty && chat.historyState.value == HistoryState.ready) {
      _toastKey.currentState?.show('아직 나눈 대화가 없어요');
      return;
    }
    final isSure = await showAssistantConfirm(
      context,
      icon: Icons.delete_outline_rounded,
      title: '대화를 모두 지울까요?',
      message: '지운 대화는 되돌릴 수 없어요. 기억은 그대로 남아요.',
      confirmLabel: '모두 지우기',
    );
    if (!isSure || !mounted) return;
    setState(() => _isForgetting = true);
    final outcome = await chat.clear();
    if (!mounted) return;
    setState(() => _isForgetting = false);
    switch (outcome) {
      case ClearOutcome.cleared:
        // The empty chat below says so.
        unawaited(Navigator.of(context).maybePop());
      case ClearOutcome.busy:
        _toastKey.currentState?.show('답을 쓰는 중이에요. 답이 끝나면 지울 수 있어요.');
      case ClearOutcome.failed:
        _toastKey.currentState?.show('대화를 지우지 못했어요. 다시 시도해 주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Stack(
      children: [
        SettingsPageScaffold(
          title: '기억과 설정',
          onRefresh: _memory.reload,
          children: [
            const _Intro(),
            const SizedBox(height: 24),
            Arrive(
              delay: const Duration(milliseconds: 240),
              child: Obx(() => _QuotaCard(quota: _service.status.value?.quota)),
            ),
            Arrive(
              delay: const Duration(milliseconds: 300),
              child: _UseCard(
                memory: _memory,
                service: _service,
                onDutyAccess: _setDutyAccess,
              ),
            ),
            _MemoryList(memory: _memory, onClearAll: _confirmClear),
            // Servers that can read a roster can forget a conversation, too.
            Obx(
              () => _service.status.value?.dutyAccess == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: SettingsGroup(
                        title: '대화',
                        children: [
                          _ForgetTile(
                            isBusy: _isForgetting,
                            onTap: _forgetConversation,
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            const Arrive(
              delay: Duration(milliseconds: 560),
              child: _PrivacyNote(),
            ),
            SizedBox(height: media.padding.bottom + 40),
          ],
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: math.max(media.padding.bottom, 16) + 8,
          child: Material(
            type: MaterialType.transparency,
            child: Center(child: ChatToastHost(key: _toastKey)),
          ),
        ),
      ],
    );
  }
}

/// The assistant's orb, and what this page is for.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return Column(
      children: [
        const SizedBox(
          width: 72,
          height: 72,
          child: Center(child: _RestingOrb()),
        ),
        const SizedBox(height: 14),
        Arrive(
          delay: const Duration(milliseconds: 120),
          child: Semantics(
            header: true,
            child: Text(
              '듀잇 AI가 기억하는 것',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                height: 1.35,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                color: colors.text,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Arrive(
          delay: const Duration(milliseconds: 180),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 310),
            child: Text(
              AppUtils.keepWords(
                '대화에서 알려 주신 내용을 기억해 다음 답에 써요. 나만 볼 수 있고, '
                '언제든 고치거나 지울 수 있어요.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: colors.secondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The orb breathes for a few seconds after the page opens, then rests,
/// so the page draws nothing while it is read.
class _RestingOrb extends StatefulWidget {
  const _RestingOrb();

  @override
  State<_RestingOrb> createState() => _RestingOrbState();
}

class _RestingOrbState extends State<_RestingOrb> {
  bool _moving = true;
  Timer? _rest;

  @override
  void initState() {
    super.initState();
    _rest = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _moving = false);
    });
  }

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: _moving,
    child: AssistantOrb(size: 56, halo: _moving, breath: 1.06),
  );
}

/// What is left of today's questions.
class _QuotaCard extends StatelessWidget {
  const _QuotaCard({required this.quota});

  final AssistantQuota? quota;

  static String _refill(DateTime? resetsAt) {
    final now = DateTime.now();
    final at = resetsAt?.toLocal();
    if (at == null) return '내일 0시에';
    final day = DateTime(at.year, at.month, at.day);
    final today = DateTime(now.year, now.month, now.day);
    final hour = '${at.hour}시';
    return switch (day.difference(today).inDays) {
      0 => '오늘 $hour에',
      1 => '내일 $hour에',
      _ => '${at.month}월 ${at.day}일 $hour에',
    };
  }

  @override
  Widget build(BuildContext context) {
    final quota = this.quota;
    return AppAnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: AssistantMotion.arrive,
      alignment: Alignment.topCenter,
      child: quota == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _quota(context, quota),
            ),
    );
  }

  Widget _quota(BuildContext context, AssistantQuota quota) {
    final colors = AssistantColors.of(context);
    final limit = math.max(quota.limit, 1);
    final remaining = quota.remaining.clamp(0, limit);
    final refill = _refill(quota.resetsAt);
    return Semantics(
      container: true,
      label: '오늘 남은 질문 ${quota.limit}번 중 $remaining번',
      child: SettingsCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        '오늘 남은 질문',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        text: '$remaining',
                        children: [
                          TextSpan(
                            text: ' / ${quota.limit}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: colors.icon,
                            ),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 8,
                    child: ColoredBox(
                      color: colors.fill,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: remaining / limit),
                        duration: AssistantMotion.reduced(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 1100),
                        curve: AssistantMotion.arrive,
                        builder: (context, value, _) => FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: value.clamp(0.0, 1.0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.accent,
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Not to how many: there are fewer on the day of joining.
                Text(
                  AppUtils.keepWords(
                    '${quota.exhausted ? '오늘 질문을 모두 썼어요. ' : ''}'
                    '$refill 다시 채워져요.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: colors.icon,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the assistant may use for its answers: what it remembers, with a note
/// while it does not, and the roster.
class _UseCard extends StatelessWidget {
  const _UseCard({
    required this.memory,
    required this.service,
    required this.onDutyAccess,
  });

  final AssistantMemoryController memory;
  final AssistantService service;
  final Future<void> Function(bool isAllowed) onDutyAccess;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final on = memory.enabled.value;
      final ready = memory.load.value == MemoryLoad.ready;
      final kept = memory.shown.isNotEmpty;
      final readsDuties = service.status.value?.dutyAccess ?? false;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            children: [
              SettingsToggleTile(
                icon: Icons.psychology_outlined,
                title: '기억 사용',
                subtitle: on
                    ? '대화에서 알게 된 내용을 기억해 답에 써요'
                    : '새로 기억하지 않고, 있는 기억도 답에 쓰지 않아요',
                checked: on,
                enabled: ready,
                onToggle: () => memory.setEnabled(!memory.enabled.value),
              ),
              // One can always take the leave back, whoever one is by now.
              if (readsDuties || service.canAskAboutDuties)
                SettingsToggleTile(
                  icon: Icons.calendar_month_outlined,
                  title: '근무표 읽기',
                  subtitle: readsDuties
                      ? '내 근무 종류와 시간만 읽어요. 친구 근무와 일지, 급여는 보내지 않아요'
                      : '근무에 대해 물으면, 읽어도 되는지 먼저 물어봐요',
                  checked: readsDuties,
                  onToggle: () => onDutyAccess(!readsDuties),
                ),
            ],
          ),
          _Reveal(
            open: ready && !on,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _Note(
                tone: 'warning',
                icon: Icons.pause_circle_outline_rounded,
                text: kept
                    ? '지금은 기억을 답에 쓰지 않아요. 다시 켜면 아래 기억을 그대로 써요.'
                    : '지금은 새로 기억하지 않아요. 다시 켜면 대화에서 알려 주신 내용을 '
                          '기억해요.',
              ),
            ),
          ),
          _Reveal(
            open: ready && memory.full,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _Note(
                tone: 'info',
                icon: Icons.info_outline_rounded,
                text:
                    '기억이 가득 찼어요(${memory.limit.value}개). 필요 없는 기억을 지우면 '
                    '새로 기억할 수 있어요.',
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// Has the conversation forgotten.
class _ForgetTile extends StatelessWidget {
  const _ForgetTile({required this.isBusy, required this.onTap});

  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SettingsTile(
    icon: Icons.delete_outline_rounded,
    title: '대화 지우기',
    subtitle: '기억과 설정은 그대로 남아요',
    enabled: !isBusy,
    onTap: onTap,
    trailing: isBusy
        ? SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AssistantColors.of(context).icon,
            ),
          )
        : null,
  );
}

/// A short note in a tinted box.
class _Note extends StatelessWidget {
  const _Note({required this.tone, required this.icon, required this.text});

  final String tone;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final (ink, surface) = tone == 'info'
        ? (colors.secondary, colors.infoSurface)
        : colors.tone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: ink),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              AppUtils.keepWords(text),
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who gets to see the memories, and who the questions.
class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    Widget note(IconData icon, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: colors.secondary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            AppUtils.keepWords(text),
            semanticsLabel: text,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: colors.secondary,
            ),
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colors.infoSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        spacing: 12,
        children: [
          note(
            Icons.lock_outline_rounded,
            '기억은 내 계정에만 저장돼요. 다른 사람은 볼 수 없고, 듀잇 AI도 다른 '
            '사용자의 기억에는 접근할 수 없어요.',
          ),
          note(
            Icons.shield_outlined,
            '질문은 듀잇 서버를 거쳐 외부 AI 회사로 가고, 거기서 답을 만들어요. '
            '환자의 이름과 호수, 번호로 보이는 말은 보내기 전에 이 폰에서 가려요.',
          ),
        ],
      ),
    );
  }
}

/// The memories by what they are about, or why there are none to show.
class _MemoryList extends StatelessWidget {
  const _MemoryList({required this.memory, required this.onClearAll});

  final AssistantMemoryController memory;
  final VoidCallback onClearAll;

  static const _order = [
    'PROFILE',
    'PREFERENCE',
    'GOAL',
    'SITUATION',
    'INSTRUCTION',
  ];

  static IconData _icon(String category) => switch (category) {
    'PROFILE' => Icons.person_outline_rounded,
    'PREFERENCE' => Icons.favorite_border_rounded,
    'GOAL' => Icons.flag_outlined,
    'SITUATION' => Icons.pending_actions_rounded,
    'INSTRUCTION' => Icons.tune_rounded,
    _ => Icons.label_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final load = memory.load.value;
      final items = memory.items.toList();
      final removing = memory.removing.toSet();
      final fresh = memory.fresh.toSet();
      final editing = memory.editing.value;
      final changed = memory.changed.value;
      final clearing = memory.clearing.value;
      final shown = items.where((m) => !removing.contains(m.id)).length;
      final ready = load == MemoryLoad.ready;

      final groups = <String, List<AssistantMemory>>{};
      for (final item in items) {
        groups.putIfAbsent(item.category, () => []).add(item);
      }
      final categories = [
        for (final code in _order)
          if (groups.containsKey(code)) code,
        for (final code in groups.keys)
          if (!_order.contains(code)) code,
      ];

      final Widget state = switch (load) {
        MemoryLoad.loading when items.isEmpty => const _LoadingCard(
          key: ValueKey('loading'),
        ),
        MemoryLoad.failed => _FailedCard(
          key: const ValueKey('failed'),
          onRetry: memory.reload,
        ),
        _ when ready && shown == 0 => const Arrive(
          key: ValueKey('empty'),
          child: _EmptyCard(),
        ),
        _ => const SizedBox(key: ValueKey('none'), width: double.infinity),
      };

      // When all go at once, they leave one after another down the page.
      final rows = <int, int>{
        for (final (index, item) in [
          for (final category in categories) ...groups[category]!,
        ].indexed)
          item.id: index,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, category) in categories.indexed)
            _Reveal(
              key: ValueKey('group-$category'),
              open: groups[category]!.any((m) => !removing.contains(m.id)),
              delay: clearing
                  ? const Duration(milliseconds: 300)
                  : Duration.zero,
              // They come once read, a little after one another.
              child: Arrive(
                delay: Duration(milliseconds: 70 * index),
                child: _Group(
                  icon: _icon(category),
                  label: groups[category]!.first.categoryLabel,
                  memory: memory,
                  items: groups[category]!,
                  removing: removing,
                  fresh: fresh,
                  editing: editing,
                  changed: changed,
                  leaveDelay: (id) => clearing
                      ? Duration(milliseconds: 70 * (rows[id] ?? 0))
                      : Duration.zero,
                ),
              ),
            ),
          AnimatedSwitcher(
            duration: AssistantMotion.reduced(context)
                ? Duration.zero
                : const Duration(milliseconds: 300),
            // As wide as the page's other cards.
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.passthrough,
              children: [...previous, ?current],
            ),
            child: Padding(
              key: state.key,
              padding: EdgeInsets.only(top: state is SizedBox ? 0 : 24),
              child: state,
            ),
          ),
          _Reveal(
            open: ready && shown > 0,
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: _ClearAllButton(onPressed: onClearAll),
            ),
          ),
        ],
      );
    });
  }
}

/// The memories about one thing, in a card under its name.
class _Group extends StatelessWidget {
  const _Group({
    required this.icon,
    required this.label,
    required this.memory,
    required this.items,
    required this.removing,
    required this.fresh,
    required this.editing,
    required this.changed,
    required this.leaveDelay,
  });

  final IconData icon;
  final String label;
  final AssistantMemoryController memory;
  final List<AssistantMemory> items;
  final Set<int> removing;
  final Set<int> fresh;
  final int? editing;
  final (int, int)? changed;

  /// How long a row waits before it leaves.
  final Duration Function(int id) leaveDelay;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final count = items.where((m) => !removing.contains(m.id)).length;
    final changed = this.changed;
    var above = 0;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Semantics(
              header: true,
              container: true,
              label: '$label $count개',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Icon(icon, size: 16, color: colors.muted),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .2,
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: colors.disabled,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SettingsCard(
            child: Column(
              children: [
                for (final item in items)
                  _Reveal(
                    key: ValueKey(item.id),
                    open: !removing.contains(item.id),
                    slide: true,
                    delay: leaveDelay(item.id),
                    child: _MemoryRow(
                      memory: item,
                      divider:
                          (removing.contains(item.id) ? above : above++) > 0,
                      fresh: fresh.contains(item.id),
                      editing: editing == item.id,
                      changed: changed != null && changed.$1 == item.id
                          ? changed.$2
                          : null,
                      onEdit: () => memory.startEditing(item.id),
                      onRemove: () => memory.remove(item.id),
                      onSave: (text) => memory.save(item.id, text),
                      onCancel: memory.stopEditing,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One memory, with ways to change it or take it away; or, while it is
/// being changed, the field for it.
class _MemoryRow extends StatelessWidget {
  const _MemoryRow({
    required this.memory,
    required this.divider,
    required this.fresh,
    required this.editing,
    required this.changed,
    required this.onEdit,
    required this.onRemove,
    required this.onSave,
    required this.onCancel,
  });

  final AssistantMemory memory;
  final bool divider;
  final bool fresh;
  final bool editing;

  /// Set when the memory was just changed, a new number for each change.
  final int? changed;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final bool Function(String text) onSave;
  final VoidCallback onCancel;

  static String _day(DateTime at) {
    final now = DateTime.now();
    final day = DateTime(at.year, at.month, at.day);
    final today = DateTime(now.year, now.month, now.day);
    final days = today.difference(day).inDays;
    if (days == 0) return '오늘';
    if (days == 1) return '어제';
    if (at.year == now.year) return '${at.month}월 ${at.day}일';
    return '${at.year}년 ${at.month}월 ${at.day}일';
  }

  static String meta(AssistantMemory memory) {
    final created = memory.createdAt;
    final updated = memory.updatedAt;
    final at = (updated ?? created)?.toLocal();
    final edited =
        created != null &&
        updated != null &&
        updated.difference(created).inSeconds.abs() > 60;
    final how = switch (memory.source) {
      'USER' => edited ? '직접 고침' : '직접 남김',
      'AGENT' => '대화에서 기억함',
      'COMPACTION' => '지난 대화를 정리하며 기억함',
      // One from a newer server: who kept it is not known here.
      _ => null,
    };
    return [if (at != null) _day(at), ?how].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final reduced = AssistantMotion.reduced(context);
    final Widget body = editing
        ? _MemoryEditor(
            key: const ValueKey('editor'),
            initial: memory.content,
            onSave: onSave,
            onCancel: onCancel,
          )
        : Padding(
            key: const ValueKey('view'),
            padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppUtils.keepWords(memory.content),
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        // New ones say so where the date is, in one place
                        // however the memory wraps.
                        Row(
                          children: [
                            if (fresh) ...[
                              _NewBadge(colors: colors),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                meta(memory),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: colors.icon,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '고치기',
                  onPressed: onEdit,
                  icon: Icon(Icons.edit_outlined, size: 19, color: colors.icon),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(44),
                  ),
                ),
                IconButton(
                  tooltip: '지우기',
                  onPressed: onRemove,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: colors.icon,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(44),
                  ),
                ),
              ],
            ),
          );

    Widget row = AppAnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: AssistantMotion.arrive,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: body,
      ),
    );
    final changed = this.changed;
    if (changed != null && !reduced) {
      // A change glows, then settles.
      row = TweenAnimationBuilder<double>(
        key: ValueKey(changed),
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOut,
        builder: (context, glow, child) => ColoredBox(
          color: colors.accentSurface.withValues(alpha: glow),
          child: child,
        ),
        child: row,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: divider
            ? Border(top: BorderSide(color: colors.rule))
            : const Border(),
      ),
      child: Semantics(
        container: true,
        label: fresh ? '새로 기억함' : null,
        child: row,
      ),
    );
  }
}

class _NewBadge extends StatelessWidget {
  const _NewBadge({required this.colors});

  final AssistantColors colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: colors.accentSurface,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      '새로',
      style: TextStyle(
        fontSize: 11,
        height: 1.4,
        fontWeight: FontWeight.w700,
        color: colors.accentInk,
      ),
    ),
  );
}

/// The field a memory is changed in, with its own buttons.
class _MemoryEditor extends StatefulWidget {
  const _MemoryEditor({
    super.key,
    required this.initial,
    required this.onSave,
    required this.onCancel,
  });

  final String initial;
  final bool Function(String text) onSave;
  final VoidCallback onCancel;

  @override
  State<_MemoryEditor> createState() => _MemoryEditorState();
}

class _MemoryEditorState extends State<_MemoryEditor> {
  // The caret waits at the end: a memory is mostly changed in part, and
  // typing over text selected for it loses keys to iOS's suggestions.
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  )..selection = TextSelection.collapsed(offset: widget.initial.length);
  final _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
    _focus.addListener(() {
      if (mounted && _focus.hasFocus != _focused) {
        setState(() => _focused = _focus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool get _canSave =>
      AssistantMemoryController.normalize(_text.text).isNotEmpty;

  void _save() {
    if (!_canSave) return;
    HapticFeedback.lightImpact();
    widget.onSave(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    const max = AssistantMemoryController.maxLength;
    final length = _text.text.length;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: colors.subtleFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _focused ? colors.accent : colors.cardBorder,
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: TextField(
                        controller: _text,
                        focusNode: _focus,
                        autofocus: true,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.done,
                        inputFormatters: const [Utf16LengthLimit(max)],
                        onSubmitted: (_) => _save(),
                        cursorColor: colors.accent,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                        decoration: InputDecoration.collapsed(
                          hintText: '기억할 내용',
                          hintStyle: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.disabled,
                          ),
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.secondary,
                      minimumSize: const Size(44, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        // A button's own style replaces the theme's font.
                        fontFamily: FontFamily.pretendard,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('취소'),
                  ),
                  const SizedBox(width: 2),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: _canSave ? 1 : .4,
                    child: TextButton(
                      onPressed: _canSave ? _save : null,
                      style: TextButton.styleFrom(
                        backgroundColor: colors.strong,
                        foregroundColor: colors.onStrong,
                        disabledBackgroundColor: colors.strong,
                        disabledForegroundColor: colors.onStrong,
                        minimumSize: const Size(52, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: FontFamily.pretendard,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('저장'),
                    ),
                  ),
                ],
              ),
            ),
            if (length >= max * .9)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Text(
                  '$length / $max',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: length >= max
                        ? colors.tone('danger').$1
                        : colors.muted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Takes every memory away, after asking.
class _ClearAllButton extends StatelessWidget {
  const _ClearAllButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return SettingsCard(
      child: Semantics(
        button: true,
        child: SettingsInkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Center(
              heightFactor: 1,
              child: Text(
                '기억 모두 지우기',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: colors.tone('danger').$1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nothing remembered yet.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return SettingsCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
        child: Column(
          children: [
            SizedBox.square(
              dimension: 56,
              child: CustomPaint(
                painter: _EmptyPainter(
                  ring: colors.cardBorder,
                  dot: colors.accentSurface,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '아직 기억한 게 없어요',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppUtils.keepWords('대화하면서 알려 주신 내용을 여기에 모아 둘게요.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: colors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A dashed ring around a soft dot: a place kept for memories.
class _EmptyPainter extends CustomPainter {
  const _EmptyPainter({required this.ring, required this.dot});

  final Color ring;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;
    final paint = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dashes = 16;
    const sweep = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * sweep,
        sweep * .4,
        false,
        paint,
      );
    }
    canvas.drawCircle(center, size.shortestSide * .16, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_EmptyPainter oldDelegate) =>
      oldDelegate.ring != ring || oldDelegate.dot != dot;
}

/// The memories on their way: their shape, softly pulsing.
class _LoadingCard extends StatefulWidget {
  const _LoadingCard({super.key});

  @override
  State<_LoadingCard> createState() => _LoadingCardState();
}

class _LoadingCardState extends State<_LoadingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: .45,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AssistantMotion.reduced(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    Widget bar(double width) => Container(
      height: 12,
      width: width,
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Semantics(
      label: '기억을 불러오고 있어요',
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _pulse,
          child: SettingsCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, width) in [
                    220.0,
                    170.0,
                    200.0,
                  ].indexed) ...[
                    if (index > 0) const SizedBox(height: 22),
                    bar(width),
                    const SizedBox(height: 8),
                    bar(90),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The memories did not load, and a way to load them again.
class _FailedCard extends StatelessWidget {
  const _FailedCard({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    return SettingsCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          children: [
            Icon(Icons.cloud_off_rounded, size: 28, color: colors.disabled),
            const SizedBox(height: 10),
            Text(
              '기억을 불러오지 못했어요',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppUtils.keepWords('연결을 확인하고 다시 불러와 주세요.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.secondary),
            ),
            const SizedBox(height: 16),
            CardButton(
              label: '다시 불러오기',
              icon: Icons.refresh_rounded,
              onPressed: () => unawaited(onRetry()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens and closes its child's room, fading it, and sliding it away when
/// [slide] as it goes.
class _Reveal extends StatefulWidget {
  const _Reveal({
    super.key,
    required this.open,
    required this.child,
    this.slide = false,
    this.delay = Duration.zero,
  });

  final bool open;
  final Widget child;
  final bool slide;
  final Duration delay;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.open ? 1 : 0,
  );
  late final Animation<double> _size = CurvedAnimation(
    parent: _controller,
    curve: const Cubic(.2, .8, .2, 1),
  );
  late final Animation<Offset> _slide = Tween(
    begin: const Offset(-.08, 0),
    end: Offset.zero,
  ).animate(_size);
  Timer? _wait;

  @override
  void didUpdateWidget(_Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    _wait?.cancel();
    if (AssistantMotion.reduced(context)) {
      _controller.value = widget.open ? 1 : 0;
      return;
    }
    void run() => widget.open ? _controller.forward() : _controller.reverse();
    if (widget.delay == Duration.zero) {
      run();
    } else {
      _wait = Timer(widget.delay, () {
        if (mounted) run();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget child = FadeTransition(opacity: _controller, child: widget.child);
    if (widget.slide) {
      child = SlideTransition(position: _slide, child: child);
    }
    final shown = IgnorePointer(
      ignoring: !widget.open,
      child: ExcludeSemantics(
        excluding: !widget.open,
        child: AnimatedBuilder(
          animation: _size,
          builder: (context, child) {
            final factor = math.max(_size.value, 0.0);
            return ClipRect(
              // Cut only while it opens or closes: open, a card's shadow
              // falls around it in full.
              clipBehavior: factor < 1 ? Clip.hardEdge : Clip.none,
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: factor,
                child: child,
              ),
            );
          },
          child: child,
        ),
      ),
    );
    // Once closed, nothing is left of it.
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => _controller.value == 0 && !widget.open
          ? const SizedBox(width: double.infinity)
          : child!,
      child: shown,
    );
  }
}
