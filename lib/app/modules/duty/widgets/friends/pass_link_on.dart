import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Hands [url] to another app with a [line] on what it is. Whether it went
/// out; when there was no way to, the person was told.
Future<bool> sendLink(BuildContext context, String line, String url) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    final result = await Share.share(
      '$line\n$url',
      subject: line,
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    );
    return result.status != ShareResultStatus.dismissed;
  } catch (_) {
    AppUtils.showSnackBar('공유 화면을 열지 못했어요. 링크 복사를 이용해 주세요');
    return false;
  }
}

Future<bool> copyLink(String url) async {
  try {
    await Clipboard.setData(ClipboardData(text: url));
    AppUtils.showSnackBar('링크를 복사했어요');
    return true;
  } catch (_) {
    AppUtils.showSnackBar('링크를 복사하지 못했어요. 다시 해 주세요');
    return false;
  }
}
