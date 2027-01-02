import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// How others get in where I am: a [code] to be called out, or [url] as a
/// picture to scan for those who stand close.
class WayIn extends StatefulWidget {
  const WayIn({
    super.key,
    required this.code,
    required this.codeLabel,
    required this.url,
    required this.qrLabel,
  });

  final BigCode code;

  /// What gets back to [code].
  final String codeLabel;
  final String url;

  /// What a screen reader calls the picture.
  final String qrLabel;

  @override
  State<WayIn> createState() => _WayInState();
}

class _WayInState extends State<WayIn> {
  bool _isThere = false;
  bool _showsPicture = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    final isThere = await Get.find<FriendService>().links.leads(widget.url);
    if (mounted) setState(() => _isThere = isThere);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (!_isThere) return widget.code;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showsPicture)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: colors.mutedSurface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                QrView(widget.url, label: widget.qrLabel),
                const SizedBox(height: 10),
                Text(
                  '휴대폰 카메라로 비추기',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          widget.code,
        const SizedBox(height: 8),
        Center(
          child: DutyCardButton(
            icon: _showsPicture
                ? Icons.dialpad_rounded
                : Icons.qr_code_2_rounded,
            label: _showsPicture ? widget.codeLabel : 'QR로 보기',
            onTap: () => setState(() => _showsPicture = !_showsPicture),
          ),
        ),
      ],
    );
  }
}

/// A code to be called out or copied down.
class BigCode extends StatelessWidget {
  const BigCode({super.key, required this.label, required this.code});

  final String label;
  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: '$label ${code.replaceAll(' ', '').split('').join(' ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            FittedBox(
              child: Text(
                code,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 52,
                  fontWeight: FontWeight.w800,
                  // Longer ones are read in two parts.
                  letterSpacing: code.length > 4 ? 6 : 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A field for a code, large enough to read while somebody calls it out.
class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.length,
    required this.hint,
    required this.formatter,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final int length;
  final String hint;
  final TextInputFormatter formatter;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) => TextField(
    cursorOpacityAnimates: false,
    controller: controller,
    autofocus: true,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: keyboardType,
    textCapitalization: textCapitalization,
    textAlign: TextAlign.center,
    maxLength: length,
    inputFormatters: [formatter],
    style: TextStyle(
      color: context.colors.text,
      fontSize: 34,
      fontWeight: FontWeight.w800,
      // The longer the code, the closer its letters.
      letterSpacing: length > 4 ? 8 : 14,
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.3,
    ),
    decoration: dutyFieldDecoration(context, hint: hint).copyWith(
      counterText: '',
      labelText: null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    ),
  );
}
