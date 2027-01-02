import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/services/phone_files.dart';
import 'package:duty_it/app/services/pictures/photo_album.dart';
import 'package:duty_it/app/services/shared_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// What can be sent, and where the phone keeps such a thing.
enum ShareKind {
  picture(
    'image/png',
    '이미지 저장',
    '사진에 저장했어요',
    '사진에 저장하지 못했어요. 설정에서 사진 권한을 확인해 주세요',
  ),
  document('application/pdf', '파일로 저장', '파일을 저장했어요', '파일을 저장하지 못했어요. 다시 해 주세요');

  const ShareKind(this.type, this.label, this.done, this.failed);

  final String type;

  /// On the button that keeps one.
  final String label;
  final String done;
  final String failed;

  static const _album = PhotoAlbum();
  static const _files = PhoneFiles();

  Future<bool> get canKeep => switch (this) {
    picture => _album.canAdd,
    document => _files.canAdd,
  };

  /// Null when the person changed their mind.
  Future<bool?> keep(Uint8List content, {required String name}) =>
      switch (this) {
        picture => _album.add(content, name: name),
        document => _files.add(content, name: name, type: type),
      };
}

/// The two things to do with what a sheet shows: keeping it on the phone and
/// handing it on.
class ShareFooter extends StatefulWidget {
  const ShareFooter({
    super.key,
    required this.kind,
    required this.name,
    required this.make,
  });

  final ShareKind kind;

  /// The file's, with its ending.
  final String name;

  /// Makes what is shown. Null while it is not there yet.
  final Future<Uint8List> Function()? make;

  @override
  State<ShareFooter> createState() => _ShareFooterState();
}

class _ShareFooterState extends State<ShareFooter> {
  /// What the phone keeps without letting the app see what else there is.
  final _canKeep = {for (final kind in ShareKind.values) kind: true};
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    for (final kind in ShareKind.values) {
      unawaited(
        kind.canKeep.then((canKeep) {
          if (mounted) setState(() => _canKeep[kind] = canKeep);
        }),
      );
    }
  }

  /// Says [otherwise] where [act] did not work.
  Future<void> _run(
    Future<bool?> Function(Uint8List content) act, {
    required String otherwise,
  }) async {
    final make = widget.make;
    if (_isBusy || make == null) return;
    setState(() => _isBusy = true);
    bool? isDone = false;
    try {
      isDone = await act(await make());
    } catch (error, stack) {
      unawaited(reportError('Sharing failed (${error.runtimeType})', stack));
    }
    if (mounted) setState(() => _isBusy = false);
    if (isDone == false) AppUtils.showSnackBar(otherwise);
  }

  Future<void> _keep() {
    final kind = widget.kind;
    final name = widget.name;
    return _run((content) async {
      final isKept = await kind.keep(content, name: name);
      if (isKept ?? false) AppUtils.showSnackBar(kind.done);
      return isKept;
    }, otherwise: kind.failed);
  }

  Future<void> _send() {
    final ShareFooter(:name, :kind) = widget;
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    return _run((content) async {
      await SharedFile.send(
        content,
        name: name,
        type: kind.type,
        origin: origin,
      );
      return true;
    }, otherwise: '공유 화면을 열지 못했어요. 다시 해 주세요');
  }

  @override
  Widget build(BuildContext context) {
    final isReady = !_isBusy && widget.make != null;
    final send = isReady ? () => unawaited(_send()) : null;
    // Whoever it is sent with may still keep it.
    if (!_canKeep[widget.kind]!) {
      return WideButton(label: '보내기', isMain: true, onTap: send);
    }
    return TwoButtons(
      quiet: widget.kind.label,
      onQuiet: isReady ? () => unawaited(_keep()) : null,
      main: '보내기',
      onMain: send,
    );
  }
}

/// What a sheet is about to send, as large as there is room for it.
class SharePreview extends StatelessWidget {
  const SharePreview({super.key, required this.spoken, required this.child});

  final String spoken;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const shape = BorderRadius.all(Radius.circular(18));
    return Semantics(
      image: true,
      label: spoken,
      excludeSemantics: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(color: context.colors.border),
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: FittedBox(child: IgnorePointer(child: child)),
        ),
      ),
    );
  }
}
