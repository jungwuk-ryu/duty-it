import 'package:flutter/material.dart';

/// Text of a field that follows what is kept of it, whoever changed that.
mixin WrittenText<T extends StatefulWidget> on State<T> {
  String get written;

  late final text = TextEditingController(text: written);
  final focus = FocusNode();

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (written == text.text) return;
    text.value = TextEditingValue(
      text: written,
      selection: TextSelection.collapsed(offset: written.length),
    );
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }
}
