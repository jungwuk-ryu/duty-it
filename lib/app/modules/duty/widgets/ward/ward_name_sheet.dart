import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Changes the name I have in the ward. The rosters know me by it, so one that
/// is in none of them is asked about once before it is taken.
class WardNameSheet extends StatefulWidget {
  const WardNameSheet(this.keeper, {super.key});

  /// In the ward [of], or in the one that is looked at.
  static Future<void> show(BuildContext context, {WardKeeper? of}) {
    final keeper = of ?? Get.find<FriendService>().ward;
    return ConditionSheet.show(context, (_) => WardNameSheet(keeper));
  }

  final WardKeeper keeper;

  @override
  State<WardNameSheet> createState() => _WardNameSheetState();
}

class _WardNameSheetState extends State<WardNameSheet> {
  WardKeeper get _keeper => widget.keeper;
  late final _name = TextEditingController(text: _keeper.ward?.me.name);
  String? _problem;

  /// The rosters do not have what was just tried.
  bool _isMissing = false;
  bool _isBusy = false;

  bool get _hasRosters => _keeper.ward?.months.isNotEmpty ?? false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
  }

  void _changed() => setState(() {
    _problem = null;
    _isMissing = false;
  });

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    setState(() => _isBusy = true);
    final result = await _keeper.saveMyName(
      name,
      // There is nothing yet to look it up in.
      evenIfMissing: _isMissing || !_hasRosters,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess(:final data):
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop();
        AppUtils.showSnackBar(
          data.ward?.me.isInRoster ?? false
              ? '‘$name’의 근무로 달력을 채웠어요'
              : '이름을 바꿨어요',
        );
      case final RequestFail fail:
        setState(() {
          final isUnknown =
              fail.response?.statusCode == HttpStatus.notFound && !_isMissing;
          _problem = switch (fail.response?.statusCode) {
            _ when isUnknown => '근무표에 ‘$name’ 이름이 없어요',
            HttpStatus.conflict =>
              '‘$name’${KoreanParticle.by(name)} 이미 들어온 사람이 있어요',
            _ => WardWords.problem(fail, '이름을 바꾸지 못했어요. 잠시 뒤 다시 해 주세요'),
          };
          _isMissing = isUnknown && _hasRosters;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    final me = _keeper.ward?.me;
    return ConditionSheet(
      title: '병동에서 쓰는 내 이름',
      note: _hasRosters ? '근무표와 같은 이름이면 자동으로 채움' : null,
      applyLabel: _isMissing ? '그래도 바꾸기' : '저장',
      canApply: name.isNotEmpty && name != me?.name,
      isBusy: _isBusy,
      onApply: () => unawaited(_save()),
      children: [
        WardNameField(_name, label: null),
        if (_problem case final problem?)
          Semantics(liveRegion: true, child: RecordNote(problem)),
        if (me?.isInRoster ?? false)
          RecordNote('‘${me!.name}’ 이름으로 채운 근무는 달력에서 사라져요'),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Where somebody writes the name they have in the roster.
class WardNameField extends StatelessWidget {
  const WardNameField(
    this.controller, {
    super.key,
    this.label = '근무표에 적힌 내 이름',
    this.focusNode,
  });

  final TextEditingController controller;

  /// Null where the title over it says it.
  final String? label;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final field = DutyTextField(
      label: '근무표에 적힌 내 이름',
      controller: controller,
      focusNode: focusNode,
      maxLength: Ward.maxPersonNameLength,
      hint: '예: 김듀잇',
    );
    return label == null ? field : LabeledField(label: label!, child: field);
  }
}
