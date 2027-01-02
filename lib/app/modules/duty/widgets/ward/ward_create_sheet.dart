import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_visibility_field.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Opens a ward: which one it is, then what others see and may do in it.
///
/// Nobody learns here whether a ward by that name is there already: names are
/// easily guessed, and who uses this app is not for others to find out. Who
/// has colleagues in one comes in by their code.
class WardCreateSheet extends StatefulWidget {
  const WardCreateSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const WardCreateSheet());

  @override
  State<WardCreateSheet> createState() => _WardCreateSheetState();
}

class _WardCreateSheetState extends State<WardCreateSheet> {
  final _service = Get.find<FriendService>();
  late final _keeper = _service.ward;
  final _hospital = TextEditingController();
  final _name = TextEditingController();
  final _myName = TextEditingController();
  final _hospitalFocus = FocusNode();

  /// Hospitals like the one being written.
  List<Company> _hospitals = const [];

  /// Which ward it is was settled. The rest is what holds in it.
  bool _isPlaced = false;
  WardVisibility _visibility = WardVisibility.joinedMonth;
  bool _asksFirst = true;
  bool _isOpenToUploads = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _hospital.addListener(_onHospital);
    _name.addListener(_changed);
    _myName.addListener(_changed);
    _hospitalFocus.addListener(_changed);
    unawaited(_fillInName());
  }

  @override
  void dispose() {
    _hospital.dispose();
    _name.dispose();
    _myName.dispose();
    _hospitalFocus.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Friends know me by a name I chose, most likely the one in the roster.
  Future<void> _fillInName() async {
    await _service.loadProfile();
    final profile = _service.profile.value;
    if (!mounted || _myName.text.isNotEmpty) return;
    if (profile != null && profile.isChosen) _myName.text = profile.name;
  }

  (String, String) get _place => (_hospital.text.trim(), _name.text.trim());

  bool get _hasPlace =>
      _place.$1.length >= Ward.minNameLength &&
      _place.$2.length >= Ward.minNameLength;

  String _lastHospital = '';

  void _onHospital() {
    _changed();
    final text = _hospital.text.trim();
    if (text == _lastHospital) return;
    _lastHospital = text;
    unawaited(_suggest(text));
  }

  Future<void> _suggest(String text) async {
    // Every letter would ask otherwise.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || text != _lastHospital) return;
    final hospitals = text.isEmpty
        ? const <Company>[]
        : await _service.api.ward.hospitalsLike(text);
    if (!mounted || text != _lastHospital) return;
    setState(
      () => _hospitals = [
        for (final hospital in hospitals)
          if (hospital.name.isNotEmpty &&
              hospital.name.length <= Ward.maxHospitalLength &&
              hospital.name != text)
            hospital,
      ],
    );
  }

  void _pickHospital(Company hospital) {
    _lastHospital = hospital.name;
    _hospitals = const [];
    _hospital.text = hospital.name;
    _hospitalFocus.unfocus();
  }

  Future<void> _create() async {
    final (hospital, name) = _place;
    setState(() => _isBusy = true);
    final result = await _keeper.create(
      hospital: hospital,
      name: name,
      myName: _myName.text.trim(),
      visibility: _visibility,
      asksFirst: _asksFirst,
      isOpenToUploads: _isOpenToUploads,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        HapticFeedback.mediumImpact();
        _enter('$name${name.endsWith('병동') ? '' : ' 병동'}이 열렸어요');
      case final RequestFail fail:
        AppUtils.showSnackBar(
          WardWords.problem(fail, '병동을 만들지 못했어요. 잠시 뒤 다시 해 주세요'),
        );
    }
  }

  void _enter(String done) {
    Navigator.of(context).pop();
    AppUtils.showSnackBar(done);
    unawaited(seeTogether(scope: FriendScope.ward));
  }

  void _putInCode() {
    final navigator = Navigator.of(context)..pop();
    unawaited(WardJoinSheet.show(navigator.context));
  }

  @override
  Widget build(BuildContext context) => _isPlaced ? _rules() : _about();

  Widget _about() {
    final hasName = _myName.text.trim().isNotEmpty;
    return ConditionSheet(
      title: '어느 병동이에요?',
      note: '동료가 먼저 만들었다면 초대 코드로 들어가요',
      canApply: _hasPlace && hasName,
      applyLabel: !_hasPlace
          ? '병원과 병동을 적어 주세요'
          : hasName
          ? '다음'
          : '내 이름을 적어 주세요',
      onApply: () => setState(() => _isPlaced = true),
      footer: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DutyCardButton(
          icon: Icons.vpn_key_outlined,
          label: '초대 코드 넣기',
          onTap: _putInCode,
        ),
      ),
      children: [
        LabeledField(
          label: '병원',
          child: DutyTextField(
            label: '병원',
            controller: _hospital,
            focusNode: _hospitalFocus,
            maxLength: Ward.maxHospitalLength,
            hint: '예: 가나대학교병원',
          ),
        ),
        if (_hospitalFocus.hasFocus)
          for (final hospital in _hospitals)
            _Hospital(hospital, onTap: () => _pickHospital(hospital)),
        const SizedBox(height: 14),
        LabeledField(
          label: '병동',
          child: DutyTextField(
            label: '병동',
            controller: _name,
            maxLength: Ward.maxNameLength,
            hint: '예: 72병동, 중환자실',
          ),
        ),
        const SizedBox(height: 14),
        WardNameField(_myName),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _rules() => ConditionSheet(
    title: '병동에서는 이렇게 보여요',
    isBusy: _isBusy,
    applyLabel: '${_place.$2} 만들기',
    onApply: () => unawaited(_create()),
    footer: Align(
      alignment: AlignmentDirectional.centerStart,
      child: DutyCardButton(
        icon: Icons.arrow_back_rounded,
        label: '앞으로 돌아가기',
        onTap: () => setState(() => _isPlaced = false),
      ),
    ),
    children: [
      const _MyWeek(),
      const RecordNote('이름과 근무만 보이고, 일정과 메모는 안 보여요'),
      WardVisibilityField(
        selected: _visibility,
        onSelected: (visibility) => setState(() => _visibility = visibility),
      ),
      const SizedBox(height: 16),
      SettingsCard(
        child: Column(
          children: [
            SettingsToggleTile(
              icon: Icons.how_to_reg_outlined,
              title: '들어올 때 내가 확인하기',
              checked: _asksFirst,
              onToggle: () async => setState(() => _asksFirst = !_asksFirst),
            ),
            Divider(
              height: 1,
              thickness: 1,
              indent: SettingsTile.textInset,
              color: context.colors.border,
            ),
            SettingsToggleTile(
              icon: Icons.photo_camera_outlined,
              title: '누구나 근무표 올리기',
              subtitle: _isOpenToUploads ? null : '나와 맡긴 사람만 올려요',
              checked: _isOpenToUploads,
              onToggle: () async =>
                  setState(() => _isOpenToUploads = !_isOpenToUploads),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ],
  );
}

/// A hospital whose name can be taken over as it is.
class _Hospital extends StatelessWidget {
  const _Hospital(this.hospital, {required this.onTap});

  final Company hospital;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hospital.name,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              if (hospital.address.isNotEmpty)
                Text(
                  hospital.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// My coming week, as those in the ward see it.
class _MyWeek extends StatelessWidget {
  const _MyWeek();

  @override
  Widget build(BuildContext context) {
    final together = Together(
      now: Get.find<DutySpaceController>().readNow(),
      roster: Get.find<DutyStore>().roster.value,
      rosters: const {},
    );
    if (!together.knowsMine) return const SizedBox.shrink();
    final mine = together.mine.asSeen;
    final days = together.days.take(7).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          DutyStrip(
            days: days,
            cell: (day) => StripDate(day, today: together.today),
          ),
          const SizedBox(height: 2),
          DutyStrip(
            days: days,
            cell: (day) => StripDuty(mine.typeOn(day), height: 32),
          ),
        ],
      ),
    );
  }
}
