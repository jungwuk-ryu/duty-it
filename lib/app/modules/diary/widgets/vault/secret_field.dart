import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/password_look.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Where the password of the diary is typed, with its name in the same line.
class SecretField extends StatelessWidget {
  const SecretField({
    super.key,
    required this.label,
    required this.controller,
    required this.isShown,
    required this.autofillHint,
    this.focusNode,
    this.hint,
    this.suffix,
    this.isWrong = false,
    this.enabled = true,
    this.action = TextInputAction.done,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;

  /// Whether the letters can be read.
  final bool isShown;

  /// Tells the phone's own passwords what this is.
  final String autofillHint;
  final FocusNode? focusNode;
  final String? hint;

  /// At the end of the line.
  final Widget? suffix;
  final bool isWrong;
  final bool enabled;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: WhileInSight(
      isSecret: isShown,
      child: TextField(
        cursorOpacityAnimates: false,
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        obscureText: !isShown,
        // Whoever reads it wants to read all of it.
        maxLines: isShown ? null : 1,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: PasswordLook.longest,
        keyboardType: TextInputType.visiblePassword,
        autofillHints: [autofillHint],
        textInputAction: action,
        // Some keyboards put a space after a word by themselves, and nobody
        // would see why the password is another one.
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        // The keyboard stays for whoever goes on to the next field.
        onEditingComplete: () {},
        onSubmitted: (_) => onSubmitted?.call(),
        onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
        style: TextStyle(
          color: context.colors.text,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        decoration:
            dutyFieldDecoration(
              context,
              hint: hint,
              suffix: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: suffix ?? const SizedBox(height: 44),
              ),
              isDoubtful: isWrong,
            ).copyWith(
              prefixIcon: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 12),
                  child: SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(58),
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: context.colors.secondaryText,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(),
            ),
      ),
    ),
  );
}

/// Shows and hides the letters of a password.
class SecretEye extends StatelessWidget {
  const SecretEye({super.key, required this.isShown, required this.onTap});

  final bool isShown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: isShown,
    enabled: true,
    label: '비밀번호 보기',
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(
          isShown ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 20,
          color: context.colors.icon,
        ),
      ),
    ),
  );
}

enum SecretTone { plain, good, bad }

/// What there is to say about a secret while it is typed.
class SecretMessage extends StatelessWidget {
  const SecretMessage(
    this.text, {
    super.key,
    this.tone = SecretTone.plain,
    this.link,
    this.onLink,
  });

  final String text;
  final SecretTone tone;

  /// Something to do about it.
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      SecretTone.plain => context.colors.secondaryText,
      SecretTone.good => context.colors.positive,
      SecretTone.bad => context.colors.accent,
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        spacing: 6,
        children: [
          if (tone == SecretTone.good)
            Icon(Icons.check_rounded, size: 18, color: color),
          Expanded(
            child: Semantics(
              // Every other letter changes what is said meanwhile.
              liveRegion: tone != SecretTone.plain,
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ),
          if (link case final link?) SecretLink(link, onTap: onLink),
        ],
      ),
    );
  }
}

/// A way out for the few who need it.
class SecretLink extends StatelessWidget {
  const SecretLink(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.secondaryText,
      minimumSize: const Size(48, 44),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        decoration: TextDecoration.underline,
      ),
    ),
    child: Text(label),
  );
}

/// Whether the keyboard leaves a sheet so little room that a picture on it has
/// to give way.
bool isTight(BuildContext context) =>
    MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom <
    620;
