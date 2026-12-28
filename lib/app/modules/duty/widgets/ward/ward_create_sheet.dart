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
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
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

/// Opens a ward: which one it is, then what others see and may do in it. A
/// ward that is there already is asked to let me in instead.
class WardCreateSheet extends StatefulWidget {
  const WardCreateSheet({super.key, this.hospital, this.name});

  static Future<void> show(
    BuildContext context, {
    String? hospital,
    String? name,
  }) => ConditionSheet.show(
    context,
    (_) => WardCreateSheet(hospital: hospital, name: name),
  );

  final String? hospital;
  final String? name;

  @override
  State<WardCreateSheet> createState() => _WardCreateSheetState();
}

class _WardCreateSheetState extends State<WardCreateSheet> {
  final _service = Get.find<FriendService>();
  late final _keeper = _service.ward;
  late final _hospital = TextEditingController(text: widget.hospital);
  late final _name = TextEditingController(text: widget.name);
  final _myName = TextEditingController();
  final _hospitalFocus = FocusNode();

  /// Hospitals like the one being written.
  List<Company> _hospitals = const [];

  /// Whether there is such a ward, null until the server said so.
  RequestResult<WardLookup>? _looked;
  Timer? _pause;

  /// Which ward it is was settled. The rest is what holds in it.
  bool _isPlaced = false;
  WardVisibility _visibility = WardVisibility.joinedMonth;
  bool _asksFirst = true;
  bool _isOpenToUploads = true;
  bool _isBusy = false;

  /// Nobody looks up what is still being written.
  static const _afterWriting = Duration(milliseconds: 450);

  @override
  void initState() {
    super.initState();
    _hospital.addListener(_onHospital);
    _name.addListener(_onPlace);
    _myName.addListener(_changed);
    _hospitalFocus.addListener(_changed);
    unawaited(_fillInName());
    if (_hasPlace) unawaited(_look());
  }

  @override
  void dispose() {
    _pause?.cancel();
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
    _onPlace();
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

  (String, String)? _lastPlace;

  void _onPlace() {
    if (_place == _lastPlace) return;
    _lastPlace = _place;
    _pause?.cancel();
    setState(() => _looked = null);
    if (_hasPlace) _pause = Timer(_afterWriting, () => unawaited(_look()));
  }

  Future<void> _look() async {
    final place = _place;
    final result = await _service.api.ward.lookUp(place.$1, place.$2);
    // Another ward may be there by now.
    if (mounted && place == _place) setState(() => _looked = result);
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
      case RequestFail(:final serverFail)
          when serverFail?.code == _alreadyThere:
        setState(() {
          _isPlaced = false;
          _looked = null;
        });
        unawaited(_look());
        AppUtils.showSnackBar('그사이 누가 먼저 만들었어요');
      case final RequestFail fail:
        AppUtils.showSnackBar(
          WardWords.problem(fail, '병동을 만들지 못했어요. 잠시 뒤 다시 해 주세요'),
        );
    }
  }

  static const _alreadyThere = 'WARD_ALREADY_EXISTS';

  Future<void> _apply() async {
    final (hospital, name) = _place;
    setState(() => _isBusy = true);
    final result = await _keeper.apply(
      hospital: hospital,
      name: name,
      myName: _myName.text.trim(),
      visibility: _visibility,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop();
        AppUtils.showSnackBar('들어가고 싶다고 알렸어요. 확인되면 알려드려요');
      case final RequestFail fail:
        AppUtils.showSnackBar(
          WardWords.problem(fail, '요청을 보내지 못했어요. 잠시 뒤 다시 해 주세요'),
        );
    }
  }

  void _enter([String? done]) {
    Navigator.of(context).pop();
    if (done != null) AppUtils.showSnackBar(done);
    unawaited(seeTogether(scope: FriendScope.ward));
  }

  @override
  Widget build(BuildContext context) => _isPlaced ? _rules() : _about();

  Widget _about() {
    final looked = _looked;
    final found = switch (looked) {
      RequestSuccess(:final data) => data,
      _ => null,
    };
    final hasName = _myName.text.trim().isNotEmpty;
    final isMine = found?.isMine ?? false;
    final (label, onApply) = switch (looked) {
      _ when !_hasPlace => ('병원과 병동을 적어 주세요', null),
      null => ('병동을 찾고 있어요', null),
      RequestFail() => ('다시 확인하기', () => unawaited(_look())),
      _ when isMine => ('보러 가기', _enter),
      _ when !hasName => ('내 이름을 적어 주세요', null),
      _ when found!.exists => ('들어가기 요청', () => unawaited(_apply())),
      _ => ('다음', () => setState(() => _isPlaced = true)),
    };
    return ConditionSheet(
      title: '어느 병동이에요?',
      note: '같이 일하는 사람이 알아볼 이름으로 적어요',
      isBusy: _isBusy,
      canApply: onApply != null,
      applyLabel: label,
      onApply: onApply ?? () {},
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
        if (looked != null) ...[
          const SizedBox(height: 14),
          Semantics(liveRegion: true, child: _Answer(found)),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _rules() => ConditionSheet(
    title: '병동에서는 이렇게 보여요',
    note: '나중에 병동 설정에서 바꿀 수 있어요',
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
      const RecordNote('이름과 근무만 보여요. 약속, 메모, 급여는 아무에게도 안 보여요.'),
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
              subtitle: '모르는 사람은 들어오지 못해요',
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
              subtitle: _isOpenToUploads ? '끄면 나와 맡긴 사람만 올려요' : '나와 맡긴 사람만 올려요',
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

/// What came of looking the ward up, null where it could not be done.
class _Answer extends StatelessWidget {
  const _Answer(this.found);

  final WardLookup? found;

  @override
  Widget build(BuildContext context) => switch (found) {
    null => const TimeTogetherCard(
      title: '그 병동이 있는지 확인하지 못했어요',
      note: '연결을 확인하고 다시 해 주세요.',
      isFound: false,
    ),
    final found when found.isMine => const TimeTogetherCard(
      title: '이미 들어와 있는 병동이에요',
    ),
    final found when found.exists => TimeTogetherCard(
      title: '이미 있는 병동이에요',
      note:
          '${found.memberCount}명이 함께 보고 있어요. 들어가고 싶다고 하면 '
          '병동을 맡은 분이 확인해요.',
    ),
    _ => const TimeTogetherCard(title: '처음 만드는 병동이에요', isFound: false),
  };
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
