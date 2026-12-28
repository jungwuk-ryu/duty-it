import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_draft.dart';
import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_check.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Whose the rows are: what was read of each name, beside the name itself.
/// Where the phone reads none, they are written here once.
class UploadNames extends StatefulWidget {
  const UploadNames({super.key, required this.controller});

  final WardUploadController controller;

  @override
  State<UploadNames> createState() => _UploadNamesState();
}

typedef _Row = ({TextEditingController field, FocusNode focus});

class _UploadNamesState extends State<UploadNames> {
  late final _controller = widget.controller;
  late final _draft = _controller.draft!;
  late final List<_Row> _rows;

  /// The row somebody is writing in.
  int? _open;

  @override
  void initState() {
    super.initState();
    _rows = [
      for (var row = 0; row < _draft.table.rows.length; row++)
        (
          field: TextEditingController(text: _draft.nameOf(row)),
          focus: FocusNode(),
        ),
    ];
    for (final (row, (:field, :focus)) in _rows.indexed) {
      field.addListener(() => _onText(row));
      focus.addListener(() => _onFocus(row));
    }
  }

  @override
  void dispose() {
    for (final (:field, :focus) in _rows) {
      field.dispose();
      focus.dispose();
    }
    super.dispose();
  }

  void _onText(int row) {
    final text = _rows[row].field.text;
    // A tap in the field moves nothing but the cursor.
    if (text.trim() == _draft.nameOf(row)) return;
    setState(() => _draft.rename(row, text));
  }

  void _onFocus(int row) {
    final hasFocus = _rows[row].focus.hasFocus;
    if (hasFocus == (_open == row)) return;
    setState(() {
      _open = hasFocus ? row : null;
      if (hasFocus) _draft.confirm(row);
    });
  }

  /// The next row below [row] with something to do. Null after the last.
  int? _after(int row) {
    for (var next = row + 1; next < _rows.length; next++) {
      if (_draft.nameOf(next).isEmpty || _draft.isDoubtful(next)) return next;
    }
    return null;
  }

  void _goOn(int row) {
    final next = _after(row);
    next == null
        ? FocusScope.of(context).unfocus()
        : _rows[next].focus.requestFocus();
  }

  void _take(int row, String name) {
    HapticFeedback.selectionClick();
    _rows[row].field.text = name;
    _goOn(row);
  }

  void _fill() {
    HapticFeedback.mediumImpact();
    _controller.fillNames();
    for (final (row, (:field, focus: _)) in _rows.indexed) {
      field.text = _draft.nameOf(row);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final people = _draft.people.length;
    final doubtful = [
      for (var row = 0; row < _rows.length; row++)
        if (_draft.isDoubtful(row)) row,
    ].length;
    final areClear = _draft.areNamesClear;
    final suggested = _open == null
        ? const <String>[]
        : _controller.suggestionsFor(_open!);
    final left = _rows.length - people;
    return QuestionPage(
      title: '이름 확인하기',
      question: _draft.wereNamesRead ? '$people명을 찾았어요' : '누구의 줄이에요?',
      note: !_draft.wereNamesRead
          ? '사진을 보고 이름을 적어 주세요. 합계처럼 사람이 아닌 줄은 비워 두세요'
          : doubtful > 0
          ? '사진과 다른 이름만 고쳐 주세요. 노란 칸은 한 번 봐 주세요'
          : '사진과 다른 이름만 고쳐 주세요',
      sectionGap: 16,
      sections: [
        if (_controller.canFillNames)
          SettingsCard(
            child: SettingsTile(
              icon: Icons.history_rounded,
              title: '지난번 이름으로 채우기',
              subtitle: '그때 근무표의 순서대로 들어가요',
              onTap: _fill,
            ),
          ),
        // As long as names are still being written they may yet come.
        if (_draft.wereNamesRead || people > left)
          if (_missing case final missing?)
            ImportProblem(missing, icon: Icons.badge_outlined),
        Column(
          key: const ValueKey('rows'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [for (var row = 0; row < _rows.length; row++) _row(row)],
        ),
        const RecordNote(
          '이름은 다음 근무표에서 다시 쓰게 이 기기에만 적어 둬요. '
          '아직 병동에 안 들어온 사람은 이름을 가려서 보여줘요.',
          top: 0,
        ),
      ],
      button: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (suggested.isNotEmpty)
            _Suggestions(suggested, onTaken: (name) => _take(_open!, name))
          else if (!areClear)
            const RecordNote('같은 이름이 있어요. 끝에 A, B를 붙여 구분해 주세요.', top: 0)
          else if (_open == null && people > 0 && left > 0)
            RecordNote('이름이 빈 $left줄은 빼고 올려요.', top: 0),
          AppNormalButton(
            text: people == 0
                ? '이름을 적어 주세요'
                : areClear
                ? '$people명으로 계속하기'
                : '같은 이름을 구분해 주세요',
            enabled: people > 0 && areClear,
            onTap: () {
              FocusScope.of(context).unfocus();
              _controller.takeNames();
            },
          ),
        ],
      ),
      onBack: _controller.back,
    );
  }

  /// Says who is in the ward and not in the roster: a name that is written
  /// another way there would leave their calendar empty.
  String? get _missing {
    final ward = _controller.ward;
    if (ward == null) return null;
    if (!_draft.has(ward.me.name)) {
      return '‘${ward.me.name}’ 이름이 안 보여요. '
          '내 줄에 이 이름을 적으면 내 달력도 채워져요';
    }
    final others = [
      for (final member in ward.members)
        if (!_draft.has(member.name)) member.name,
    ];
    if (others.isEmpty) return null;
    return '병동에 들어온 ${FriendWords.names(others)}이 안 보여요. '
        '표에 있다면 이름을 똑같이 적어 주세요';
  }

  Widget _row(int row) {
    final (:field, :focus) = _rows[row];
    final me = _controller.ward?.me.name;
    final isMe = me != null && WardDraft.areSame(_draft.nameOf(row), me);
    final needsLook = _draft.isDoubtful(row) || _draft.isDouble(row);
    return _NameRow(
      piece: CapturePiece(
        image: _controller.picture,
        box: _draft.nameBoxOf(row),
        width: _draft.table.picture.width,
      ),
      // All of them are as wide as the first, one under the other.
      shape: switch (_draft.nameBoxOf(0)) {
        final box => box.width / box.height,
      },
      field: DutyTextField(
        label: '${row + 1}번째 줄 이름',
        controller: field,
        focusNode: focus,
        maxLength: Ward.maxPersonNameLength,
        hint: '이름',
        isDoubtful: needsLook,
        onNext: _after(row) == null ? null : () => _goOn(row),
        suffix: needsLook
            ? const Padding(
                padding: EdgeInsetsDirectional.only(end: 12),
                child: LookBadge('?', label: '확인 필요'),
              )
            : isMe
            ? const Padding(
                padding: EdgeInsetsDirectional.only(end: 10),
                child: _Me(),
              )
            : null,
      ),
    );
  }
}

/// A name on the photo, and what was made of it.
class _NameRow extends StatelessWidget {
  const _NameRow({
    required this.piece,
    required this.shape,
    required this.field,
  });

  final Widget piece;

  /// How much wider the piece is than high.
  final double shape;
  final Widget field;

  static const _height = 46.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(
        math.min(_height * shape, constraints.maxWidth * .42),
        _height,
      );
      final shown = ExcludeSemantics(
        child: SizedBox.fromSize(size: size, child: piece),
      );
      // Beside each other as long as a name of four letters fits.
      final least = MediaQuery.textScalerOf(context).scale(16) * 4.6 + 40;
      if (constraints.maxWidth - size.width - 10 < least) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [shown, field],
          ),
        );
      }
      return Row(
        spacing: 10,
        children: [
          shown,
          Expanded(child: field),
        ],
      );
    },
  );
}

/// Says that a row is mine.
class _Me extends StatelessWidget {
  const _Me();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: context.colors.text,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      '나',
      semanticsLabel: '내 줄',
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      style: TextStyle(
        color: context.colors.canvas,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        height: 1.35,
      ),
    ),
  );
}

/// Who it may be, a tap away while somebody is writing.
class _Suggestions extends StatelessWidget {
  const _Suggestions(this.names, {required this.onTaken});

  final List<String> names;
  final ValueChanged<String> onTaken;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    // The keyboard stays for the next name.
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        spacing: 7,
        children: [
          for (final name in names)
            CategoryTag(
              name: name,
              isSelected: false,
              compact: true,
              onTap: () => onTaken(name),
            ),
        ],
      ),
    ),
  );
}
