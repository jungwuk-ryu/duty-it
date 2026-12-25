import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

class JobDetailMedia extends StatelessWidget {
  final String? imageUrl;

  const JobDetailMedia({super.key, required this.imageUrl});

  static const double _figmaWidth = 392;
  static const double _figmaHeight = 483;
  static const double _mediaAspectRatio = _figmaWidth / _figmaHeight;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    if (url == null || !isImage(url)) return const SizedBox.shrink();

    return AspectRatio(
      aspectRatio: _mediaAspectRatio,
      child: CachedNetworkImage(
        imageUrl: url,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        placeholder: (_, _) => const _JobDetailMediaPlaceholder(),
        errorWidget: (_, _, _) => const _JobDetailMediaPlaceholder(),
      ),
    );
  }

  /// Whether [url], a posting's attachment, is a picture to show.
  static bool isImage(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || !uri.hasScheme) return false;
    final path = uri.path.toLowerCase();
    return path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.webp') ||
        path.endsWith('.gif');
  }
}

class _JobDetailMediaPlaceholder extends StatelessWidget {
  const _JobDetailMediaPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: context.colors.border,
      alignment: Alignment.center,
      child: Text(
        'IMG',
        style: TextStyle(
          color: context.colors.text,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.20,
        ),
      ),
    );
  }
}
