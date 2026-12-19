import 'package:duty_it/app/widgets/duit_detail_actions_menu.dart';
import 'package:duty_it/app/widgets/duit_glass_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// A detail page's menu: copy or share its outside link, and bookmark it.
class LinkActionsMenu extends StatefulWidget {
  const LinkActionsMenu({
    super.key,
    required this.tooltip,
    required this.title,
    required this.link,
    required this.copiedMessage,
    required this.isBookmarked,
    required this.onBookmarkTap,
  });

  final String tooltip;

  /// What a share leads with, above the link.
  final String title;

  /// The page's outside link. Without one, copying and sharing are off.
  final Uri? link;
  final String copiedMessage;
  final bool isBookmarked;
  final Future<void> Function() onBookmarkTap;

  @override
  State<LinkActionsMenu> createState() => _LinkActionsMenuState();
}

class _LinkActionsMenuState extends State<LinkActionsMenu> {
  bool _shareBusy = false;
  bool _bookmarkBusy = false;

  @override
  Widget build(BuildContext context) {
    final hasLink = widget.link != null;
    return DuitDetailActionsMenu(
      tooltip: widget.tooltip,
      items: [
        DuitGlassMenuItem(
          label: '링크 복사',
          leadingIcon: const Icon(Icons.link_rounded, size: 20),
          onPressed: hasLink ? _copyLink : null,
        ),
        DuitGlassMenuItem(
          label: '공유',
          leadingIcon: const Icon(Icons.ios_share_rounded, size: 20),
          onPressed: hasLink && !_shareBusy ? _share : null,
        ),
        DuitGlassMenuItem(
          label: widget.isBookmarked ? '북마크 해제' : '북마크',
          leadingIcon: Icon(
            widget.isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            size: 20,
          ),
          onPressed: _bookmarkBusy ? null : _bookmark,
        ),
      ],
    );
  }

  void _message(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _copyLink() async {
    if (!mounted) return;
    final uri = widget.link;
    if (uri == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      _message(widget.copiedMessage);
    } catch (_) {
      _message('링크를 복사하지 못했어요. 다시 시도해 주세요.');
    }
  }

  Future<void> _share() async {
    if (!mounted) return;
    final uri = widget.link;
    if (_shareBusy || uri == null) return;
    setState(() => _shareBusy = true);
    try {
      final box = context.findRenderObject() as RenderBox?;
      await Share.share(
        '${widget.title}\n$uri',
        subject: widget.title,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      _message('공유 화면을 열지 못했어요. 링크 복사를 이용해 주세요.');
    } finally {
      if (mounted) setState(() => _shareBusy = false);
    }
  }

  Future<void> _bookmark() async {
    if (!mounted || _bookmarkBusy) return;
    setState(() => _bookmarkBusy = true);
    try {
      await widget.onBookmarkTap();
    } catch (_) {
      _message('북마크를 수정하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }
}
