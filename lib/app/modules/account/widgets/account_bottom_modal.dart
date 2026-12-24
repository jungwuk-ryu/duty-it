import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:get/get.dart';

class AccountBottomModal extends StatefulWidget {
  const AccountBottomModal({super.key});

  @override
  State<AccountBottomModal> createState() => _AccountBottomModalState();
}

class _AccountBottomModalState extends State<AccountBottomModal> {
  /// What keyboards with ㅣ, ㆍ and ㅡ for vowels type on the way to a letter:
  /// ㅇㆍ becomes 어 with the next key. Each keyboard has its own dots.
  static const _dots = 'ㆍ\u119E\u11A2·•‥﹕';

  late final TextEditingController editingController;

  final int _maxLen = 10;
  final int _minLen = 2;
  int _txtLen = 0;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();

    String username = Get.find<AccountViewController>().getUserName();
    editingController = TextEditingController(text: username);
    editingController.addListener(() => _onTextChanged());
    _txtLen = username.length;
  }

  @override
  void dispose() {
    editingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 17,
        right: 17,
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppBottomSheetHandle(),
          Text(
            "닉네임 수정",
            style: TextStyle(
              height: 1.60,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.colors.text,
            ),
          ),
          SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: TextField(
                  controller: editingController,
                  autofocus: true,
                  maxLength: _maxLen,
                  // The tenth letter may take a dot before it is whole.
                  maxLengthEnforcement:
                      MaxLengthEnforcement.truncateAfterCompositionEnds,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp('[A-Za-z0-9가-힣ㄱ-ㅎㅏ-ㅣ $_dots]'),
                    ),
                  ],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onSubmitted(),
                  decoration: InputDecoration.collapsed(
                    hintText: "도라지 감자도리",
                    hintStyle: TextStyle(color: context.colors.muted),
                  ).copyWith(counterText: ''),
                ),
              ),
              SizedBox(width: 5),
              Text(
                "$_txtLen/$_maxLen",
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 13,
                  height: 1.20,
                ),
              ),
              SizedBox(width: 12),
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  setState(() {
                    editingController.clear();
                  });
                },
                child: Icon(
                  Icons.cancel_rounded,
                  color: context.colors.disabled,
                  size: 16,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 1,
            width: double.infinity,
            child: ColoredBox(color: context.colors.muted),
          ),

          SizedBox(height: 16),
          Text(
            "닉네임은 2~10자의 한글·영문·숫자만 가능하며, 변경 시 되돌릴 수 없습니다",
            style: TextStyle(
              color: context.colors.icon,
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 1.20,
            ),
          ),
          SizedBox(height: 40),
        ],
      ),
    );
  }

  void _onTextChanged() {
    String txt = editingController.text;

    setState(() {
      _txtLen = txt.length;
    });
  }

  Future<void> onSubmitted() async {
    if (_isSending) return;
    final AccountViewController controller = Get.find<AccountViewController>();

    var newName = editingController.text.trim();
    if (newName.length < _minLen || newName.length > _maxLen) {
      AppUtils.showSnackBar('닉네임은 $_minLen~$_maxLen자여야 합니다.');
      return;
    }
    if (newName.contains(RegExp('[$_dots]'))) {
      AppUtils.showSnackBar('닉네임은 한글·영문·숫자만 쓸 수 있어요');
      return;
    }

    _isSending = true;
    var available = await controller.isNicknameAvailable(newName);
    if (!available) {
      _isSending = false;
      AppUtils.showSnackBar('이 닉네임은 사용할 수 없어요');
      return;
    }

    bool result = await controller.setUserName(newName);
    _isSending = false;
    if (result) {
      // The sheet may have been closed in the meantime, with a page below
      // that is not to go with it.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        AppUtils.back();
      }
      AppUtils.showSnackBar('닉네임이 변경되었어요');
    } else {
      AppUtils.showSnackBar('닉네임을 변경하지 못했어요');
    }

    controller.fetchUser();
  }
}
