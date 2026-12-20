import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_detail_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_ai_details.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_session_card.dart';
import 'package:duty_it/app/services/event_content_service.dart';
import 'package:duty_it/app/widgets/ai_summary_card.dart';
import 'package:duty_it/app/widgets/detail_action_bar.dart';
import 'package:duty_it/app/widgets/detail_page_layout.dart';
import 'package:duty_it/app/widgets/detail_page_parts.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/event_image_backdrop.dart';
import 'package:duty_it/app/widgets/event_poster_image.dart';
import 'package:duty_it/app/widgets/event_poster_viewer.dart';
import 'package:duty_it/app/widgets/info_chip_wrap.dart';
import 'package:duty_it/app/widgets/link_actions_menu.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// A volunteer program's page: what it is and when, what AI read out of
/// its posting, who may join, and where to apply.
class VolunteerDetailView extends StatefulWidget {
  const VolunteerDetailView({super.key, this.controller});

  /// The page's controller. Left out, as the route leaves it, the page makes
  /// its own from the route's arguments, so one program's page can open
  /// over another's.
  final VolunteerDetailController? controller;

  @override
  State<VolunteerDetailView> createState() => _VolunteerDetailViewState();
}

class _VolunteerDetailViewState extends State<VolunteerDetailView>
    with SignInRefresh {
  late final String _tag = 'volunteer-detail-${identityHashCode(this)}';
  VolunteerDetailController? _controller;

  @override
  void initState() {
    super.initState();
    final given = widget.controller;
    if (given != null) {
      _controller = given;
      return;
    }
    final controller = VolunteerDetailController.fromArguments(Get.arguments);
    if (controller == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppUtils.showSnackBar('봉사 정보를 불러오지 못했어요.');
        Get.back();
      });
      return;
    }
    _controller = Get.put(controller, tag: _tag);
  }

  @override
  void dispose() {
    if (widget.controller == null && _controller != null) {
      Get.delete<VolunteerDetailController>(tag: _tag);
    }
    super.dispose();
  }

  // The program came from a guest's list; load the account's bookmark.
  @override
  void onSignedIn() => _controller?.load();

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return Scaffold(backgroundColor: context.colors.canvas);
    }
    return Obx(() {
      final thumbnail = controller.program.thumbnail ?? '';
      return EventImageBackdrop(
        image: AppUtils.isHttpUrl(thumbnail)
            ? CachedNetworkImageProvider(thumbnail)
            : null,
        child: _VolunteerDetailContent(controller: controller),
      );
    });
  }
}

/// The page's content, built under the backdrop so that it takes the
/// poster's dark colors when there is a poster.
class _VolunteerDetailContent extends StatefulWidget {
  const _VolunteerDetailContent({required this.controller});

  final VolunteerDetailController controller;

  @override
  State<_VolunteerDetailContent> createState() =>
      _VolunteerDetailContentState();
}

class _VolunteerDetailContentState extends State<_VolunteerDetailContent> {
  // Keeps in-flight menu actions when folding moves the menu between bars.
  final _actionsKey = GlobalKey();
  final _sessionsKey = GlobalKey();
  final _posterHeroTag = Object();

  @override
  Widget build(BuildContext context) => _page(widget.controller);

  Widget _page(VolunteerDetailController controller) {
    final layout = DuoLayoutData.of(context);
    final edge = layout.verticalBarEdge;
    final media = MediaQuery.of(context);
    final sideWidth = layout.sideBarWidth(media);
    final contentInsets = EdgeInsets.only(
      left: edge == 'left' ? sideWidth : media.padding.left,
      right: edge == 'right' ? sideWidth : media.padding.right,
    );
    return DuitDetailScaffold(
      title: const SizedBox.shrink(),
      actions: Obx(
        () => controller.hasProgram.value
            ? LinkActionsMenu(
                key: _actionsKey,
                tooltip: '봉사 더보기',
                title: controller.program.title,
                link: controller.shareLink,
                copiedMessage: '봉사 신청 링크를 복사했어요.',
                isBookmarked: controller.program.isBookmarked,
                onBookmarkTap: controller.toggleBookmark,
              )
            : const SizedBox.shrink(),
      ),
      onBack: Get.back,
      extendBodyBehindAppBar: true,
      // Read the top padding the scaffold reserves for its app bar.
      body: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeLeft: true,
          removeRight: true,
          child: Obx(() {
            if (!controller.hasProgram.value) {
              return _placeholder(controller);
            }
            final program = controller.program;
            final detail = controller.detail;
            return Stack(
              fit: StackFit.expand,
              children: [
                DetailPageLayout(
                  contentInsets: contentInsets,
                  header: _banner(controller),
                  safeLeft: edge == 'left' ? sideWidth : media.padding.left,
                  poster: _poster(program),
                  actions: _bottomBar(controller),
                  information: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: _information(controller, program, detail),
                    ),
                  ),
                ),
                if (controller.isLoading.value)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: context.colors.accent,
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }

  /// What a page opened by id alone shows until the program arrives.
  Widget _placeholder(VolunteerDetailController controller) {
    final top = MediaQuery.paddingOf(context).top;
    final Widget child;
    if (controller.isGone.value) {
      child = EmptyStateMessage(
        icon: Icons.search_off_rounded,
        title: '봉사를 찾을 수 없어요',
        message: '모집이 끝나 내려간 봉사일 수 있어요.',
        actionLabel: '돌아가기',
        onAction: Get.back,
      );
    } else if (controller.loadFailed.value) {
      child = EmptyStateMessage(
        icon: Icons.wifi_off_rounded,
        title: '봉사 정보를 불러오지 못했어요',
        message: '연결 상태를 확인하고 다시 시도해 주세요.',
        actionLabel: '다시 시도',
        onAction: controller.load,
      );
    } else {
      child = const CircularProgressIndicator.adaptive();
    }
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Center(child: child),
    );
  }

  Widget? _banner(VolunteerDetailController controller) {
    if (controller.isGone.value) {
      return MaterialBanner(
        content: const Text('더 이상 모집 정보를 볼 수 없는 봉사예요.'),
        backgroundColor: context.colors.subtleSurface,
        actions: [TextButton(onPressed: Get.back, child: const Text('돌아가기'))],
      );
    }
    if (!controller.loadFailed.value) return null;
    return MaterialBanner(
      content: const Text('최신 봉사 정보를 불러오지 못했어요.'),
      backgroundColor: context.colors.subtleSurface,
      actions: [
        TextButton(onPressed: controller.load, child: const Text('다시 시도')),
      ],
    );
  }

  Widget? _poster(VolunteerProgram program) {
    final thumbnail = program.thumbnail ?? '';
    if (!AppUtils.isHttpUrl(thumbnail)) return null;
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Builder(
        builder: (source) => Semantics(
          button: true,
          label: '${program.title} 포스터 전체 보기',
          excludeSemantics: true,
          onTap: () => _showPoster(source, program, thumbnail),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            excludeFromSemantics: true,
            onTap: () => _showPoster(source, program, thumbnail),
            child: EventPosterImage(
              imageUrl: thumbnail,
              heroTag: _posterHeroTag,
            ),
          ),
        ),
      ),
    );
  }

  void _showPoster(BuildContext source, VolunteerProgram program, String url) =>
      EventPosterViewer.show(
        source,
        image: CachedNetworkImageProvider(url),
        title: program.title,
        host: program.organization.name,
        heroTag: _posterHeroTag,
      );

  Widget _information(
    VolunteerDetailController controller,
    VolunteerProgram program,
    VolunteerProgramDetail? detail,
  ) {
    final colors = context.colors;
    final status = VolunteerText.pageStatus(program);
    final chips = [
      for (final tag in program.tags) tag.displayName,
      for (final source in program.sources)
        if (source.recordsHours) '${source.shortName} 봉사',
    ];
    final sessions = detail?.sessions ?? const <VolunteerSession>[];
    final sections = <Widget>[
      _schedule(program, detail),
      if (sessions.length > 1) _sessions(controller, program, sessions),
      ?_aiSection(controller, detail),
      ?_posting(detail),
      ?_conditions(program, detail),
      _organization(controller, program, detail),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            DetailTag(
              program.category.displayName,
              background: colors.mutedSurface,
              foreground: colors.text,
            ),
            if (status.isNotEmpty)
              DetailTag(
                status,
                background: program.status == VolunteerStatus.closed
                    ? colors.mutedSurface
                    : colors.accentSurface,
                foreground: program.status == VolunteerStatus.closed
                    ? colors.muted
                    : colors.accent,
              ),
          ],
        ),
        const SizedBox(height: 15),
        Semantics(
          header: true,
          child: Text(
            program.title,
            style: TextStyle(
              color: colors.text,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
        ),
        if (program.organization.name.isNotEmpty) ...[
          const SizedBox(height: 9),
          Text(
            program.organization.name,
            style: TextStyle(color: colors.muted, fontSize: 14),
          ),
        ],
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 16),
          InfoChipWrap(chips: chips),
        ],
        for (final section in sections) ...[
          const SizedBox(height: 28),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 23),
          section,
        ],
        const SizedBox(height: 24),
        _sourceNote(controller, program),
      ],
    );
  }

  Widget _schedule(VolunteerProgram program, VolunteerProgramDetail? detail) {
    final sessions = detail?.sessions ?? const <VolunteerSession>[];
    final single = sessions.length == 1 ? sessions.single : null;
    final activity = VolunteerText.period(
      program.activityStartDate,
      program.activityEndDate,
    );
    final rhythm = [
      single?.scheduleText ??
          VolunteerText.schedule(program.weekdays, program.timeSlots),
      VolunteerText.timeRange(
        single?.activityStartTime,
        single?.activityEndTime,
      ),
    ].nonNulls.join(' · ');
    final recruitment = VolunteerText.period(
      program.recruitStartDate,
      program.recruitEndDate,
    );
    final place = program.isOnline
        ? VolunteerTag.online.displayName
        : program.place ?? detail?.address ?? VolunteerText.location(program);
    final address = detail?.address;
    final headcount = VolunteerText.headcount(
      program.recruitCount,
      program.appliedCount,
    );
    final rows = [
      DetailInfoRow(
        icon: Icons.event_outlined,
        label: '활동 일정',
        value: activity ?? (rhythm.isEmpty ? '모집 공고에서 확인해 주세요' : rhythm),
        note: activity == null || rhythm.isEmpty ? null : rhythm,
      ),
      if (recruitment != null)
        DetailInfoRow(
          icon: Icons.schedule_outlined,
          label: '모집 기간',
          value: recruitment,
          note: program.status == VolunteerStatus.upcoming
              ? '모집이 시작되면 신청할 수 있어요'
              : null,
        ),
      if (place != null)
        DetailInfoRow(
          icon: program.isOnline
              ? Icons.wifi_tethering_rounded
              : Icons.place_outlined,
          label: '장소',
          value: place,
          note: address != null && address != place ? address : null,
        ),
      if (headcount != null)
        DetailInfoRow(
          icon: Icons.groups_outlined,
          label: '모집 인원',
          value: headcount,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailSectionHeading('일정 안내'),
        const SizedBox(height: 20),
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const SizedBox(height: 22),
          row,
        ],
      ],
    );
  }

  Widget _sessions(
    VolunteerDetailController controller,
    VolunteerProgram program,
    List<VolunteerSession> sessions,
  ) {
    final open = [
      for (final session in sessions)
        if (!session.isClosed) session,
    ];
    final closed = [
      for (final session in sessions)
        if (session.isClosed) session,
    ];
    Widget card(VolunteerSession session) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: VolunteerSessionCard(
        session: session,
        programTitle: program.title,
        onOpen: AppUtils.isHttpUrl(session.applyUrl)
            ? () => controller.openPortal(session.applyUrl)
            : null,
      ),
    );
    return Column(
      key: _sessionsKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailSectionHeading(
          '모집 회차',
          trailing: open.isEmpty ? '모두 마감' : '신청할 수 있는 회차 ${open.length}개',
        ),
        const SizedBox(height: 2),
        for (final session in open) card(session),
        if (closed.isNotEmpty)
          _ClosedSessions(
            count: closed.length,
            startOpen: open.isEmpty,
            children: [for (final session in closed) card(session)],
          ),
      ],
    );
  }

  Widget? _aiSection(
    VolunteerDetailController controller,
    VolunteerProgramDetail? detail,
  ) {
    final ai = detail?.ai;
    final Widget card;
    if (ai != null) {
      card = AiSummaryCard(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ai.summary.isNotEmpty)
              SelectableText(
                ai.summary,
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.6,
                ),
              ),
            if (ai.summary.isNotEmpty && ai.details.isNotEmpty)
              const SizedBox(height: 12),
            if (ai.details.isNotEmpty) VolunteerAiDetails(ai.details),
          ],
        ),
        disclaimer: 'AI가 모집 공고를 바탕으로 정리한 내용으로, 일부 정보가 정확하지 않을 수 있어요. 신청 전 모집 공고에서 확인해 주세요.',
      );
    } else {
      final result = controller.eventContent.value;
      final eventId = detail?.event?.id ?? controller.program.eventId;
      if (eventId == null) return null;
      if (result == null) {
        card = const AiSummaryFrame(
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Flexible(child: Text('봉사 내용을 불러오는 중이에요.')),
            ],
          ),
        );
      } else if (result.availability == EventContentAvailability.available) {
        card = AiSummaryCard(
          body: SelectableText(
            result.body!,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 14,
              height: 1.75,
            ),
          ),
          disclaimer: 'AI가 모집 자료를 바탕으로 정리한 내용으로, 일부 정보가 정확하지 않을 수 있어요. 신청 전 주최 페이지에서 확인해 주세요.',
        );
      } else {
        return null;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailSectionHeading('봉사 내용'),
        const SizedBox(height: 12),
        card,
      ],
    );
  }

  Widget? _posting(VolunteerProgramDetail? detail) {
    final content = detail?.content;
    if (content == null) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailSectionHeading('모집 공고'),
        const SizedBox(height: 12),
        _PostingText(content, truncated: detail!.contentTruncated),
      ],
    );
  }

  Widget? _conditions(
    VolunteerProgram program,
    VolunteerProgramDetail? detail,
  ) {
    final eligibility = VolunteerText.eligibility(program.eligibleFor);
    final evidence = detail?.ai?.eligibilityEvidence;
    final age = VolunteerText.age(detail?.minAge, detail?.maxAge);
    final rows = [
      if (eligibility != null)
        DetailInfoRow(
          icon: Icons.badge_outlined,
          label: '참여할 수 있는 사람',
          value: eligibility,
          note: evidence == null ? null : '공고 내용 · $evidence',
        ),
      if (detail?.requirements case final requirements?)
        DetailInfoRow(
          icon: Icons.checklist_rounded,
          label: '자격 요건',
          value: requirements,
        ),
      if (detail?.targetGroup case final targetGroup?)
        DetailInfoRow(
          icon: Icons.volunteer_activism_outlined,
          label: '봉사 대상',
          value: targetGroup,
        ),
      if (detail?.preTraining case final preTraining?)
        DetailInfoRow(
          icon: Icons.school_outlined,
          label: '사전 교육',
          value: preTraining,
        ),
      if (age != null)
        DetailInfoRow(icon: Icons.cake_outlined, label: '나이', value: age),
      if (detail?.gender case final gender?)
        DetailInfoRow(
          icon: Icons.person_outline_rounded,
          label: '성별',
          value: gender,
        ),
    ];
    if (rows.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailSectionHeading('참여 조건'),
        const SizedBox(height: 20),
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const SizedBox(height: 22),
          row,
        ],
      ],
    );
  }

  Widget _organization(
    VolunteerDetailController controller,
    VolunteerProgram program,
    VolunteerProgramDetail? detail,
  ) {
    final organization = program.organization;
    final phone = detail?.phone;
    final location = VolunteerText.location(program);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DetailSectionHeading('기관 안내'),
        const SizedBox(height: 14),
        _OrganizationCard(
          name: organization.name.isEmpty ? '기관 정보 없음' : organization.name,
          location: program.isOnline ? null : location,
          onTap: organization.id > 0 ? controller.openOrganization : null,
        ),
        if (phone != null) ...[
          const SizedBox(height: 10),
          _PhoneRow(phone: phone, onCall: () => controller.call(phone)),
        ],
      ],
    );
  }

  Widget _sourceNote(
    VolunteerDetailController controller,
    VolunteerProgram program,
  ) {
    final portals = [
      for (final source in program.sources)
        if (source.recordsHours) source,
    ];
    // Names the page the action bar opens.
    final page = switch (controller.applyPlan) {
      VolunteerApplyLink(viaOrganizer: true) => '주최 페이지',
      _ => '모집 페이지',
    };
    final text = portals.isEmpty
        ? '자세한 내용과 신청은 $page에서 확인해 주세요.'
        : '${VolunteerText.sources(portals)}에 올라온 봉사예요. 신청 방법과 봉사 시간 인정은 포털의 안내를 따라 주세요.';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.subtleSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        AppUtils.keepWords(text),
        style: TextStyle(
          color: context.colors.muted,
          fontSize: 12,
          height: 1.7,
        ),
      ),
    );
  }

  Widget _bottomBar(VolunteerDetailController controller) {
    final plan = controller.applyPlan;
    final phone = controller.detail?.phone;
    final (
      String label,
      IconData icon,
      VoidCallback? onPressed,
    ) = switch (plan) {
      VolunteerApplyLoading() => (
        '신청 정보를 확인하고 있어요',
        Icons.hourglass_top_rounded,
        null,
      ),
      VolunteerApplyChooseSession() => (
        '신청할 회차 고르기',
        Icons.event_available_rounded,
        _showSessions,
      ),
      VolunteerApplyLink(viaOrganizer: true) => (
        '주최 페이지에서 자세히 보기',
        Icons.open_in_new_rounded,
        () => controller.openApplyLink(plan),
      ),
      VolunteerApplyLink(:final source) => (
        _applyLabel(controller.program.status, source),
        Icons.open_in_new_rounded,
        () => controller.openApplyLink(plan),
      ),
      VolunteerApplyNone() when phone != null => (
        '기관에 전화로 문의하기',
        Icons.call_outlined,
        () => controller.call(phone),
      ),
      VolunteerApplyNone() => ('신청 링크가 없어요', Icons.link_off_rounded, null),
    };
    return DetailActionBar(
      isBookmarked: controller.program.isBookmarked,
      onBookmarkTap: controller.bookmarkBusy.value
          ? null
          : () {
              HapticFeedback.mediumImpact();
              controller.toggleBookmark();
            },
      label: label,
      icon: icon,
      onPressed: onPressed,
    );
  }

  static String _applyLabel(VolunteerStatus status, VolunteerSource? source) {
    if (status == VolunteerStatus.closed ||
        status == VolunteerStatus.upcoming) {
      return '모집 공고 보기';
    }
    return switch (source) {
      VolunteerSource.v1365 ||
      VolunteerSource.vms => '${source!.shortName}에서 신청하기',
      _ => '신청 페이지로 가기',
    };
  }

  void _showSessions() {
    final target = _sessionsKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: DuoMotion.durationOf(context),
      curve: Curves.easeOutCubic,
    );
  }
}

/// Sessions whose applications closed, folded away under their count.
class _ClosedSessions extends StatefulWidget {
  const _ClosedSessions({
    required this.count,
    required this.startOpen,
    required this.children,
  });

  final int count;
  final bool startOpen;
  final List<Widget> children;

  @override
  State<_ClosedSessions> createState() => _ClosedSessionsState();
}

class _ClosedSessionsState extends State<_ClosedSessions> {
  late bool _open = widget.startOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => setState(() => _open = !_open),
          style: TextButton.styleFrom(
            foregroundColor: context.colors.secondaryText,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          icon: AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 180),
            child: const Icon(Icons.expand_more_rounded, size: 20),
          ),
          label: Text('지난 모집 ${widget.count}개'),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Column(children: widget.children)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// The posting's own text, folded to a few lines until asked for.
class _PostingText extends StatefulWidget {
  const _PostingText(this.text, {required this.truncated});

  final String text;

  /// The portal cut the text short; the rest is on its page.
  final bool truncated;

  @override
  State<_PostingText> createState() => _PostingTextState();
}

class _PostingTextState extends State<_PostingText> {
  static const _foldedLines = 8;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: context.colors.secondaryText,
      fontSize: 14,
      height: 1.75,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _foldedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final folds = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _expanded || !folds
                  ? SelectableText(widget.text, style: style)
                  : Text(
                      widget.text,
                      style: style,
                      maxLines: _foldedLines,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            if (folds)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: Text(_expanded ? '접기' : '더 보기'),
              ),
            if (widget.truncated && (_expanded || !folds)) ...[
              const SizedBox(height: 8),
              Text(
                '공고가 길어 앞부분만 보여요. 전체 내용은 모집 공고에서 확인해 주세요.',
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _OrganizationCard extends StatelessWidget {
  const _OrganizationCard({
    required this.name,
    required this.location,
    required this.onTap,
  });

  final String name;
  final String? location;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final location = this.location;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          button: onTap != null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.accentSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.volunteer_activism_rounded,
                    size: 22,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          ?location,
                          if (onTap != null) '이 기관의 봉사 보기',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right_rounded, color: colors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.phone, required this.onCall});

  final String phone;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(Icons.call_outlined, size: 21, color: colors.muted),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '기관 대표 번호',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              const SizedBox(height: 4),
              SelectableText(
                phone,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: onCall,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.text,
            side: BorderSide(color: colors.border),
            minimumSize: const Size(0, 40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('전화하기'),
        ),
      ],
    );
  }
}
