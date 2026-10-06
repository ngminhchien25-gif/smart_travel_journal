import 'dart:io';

import 'package:flutter/material.dart';

class NoteImageView extends StatelessWidget {
  const NoteImageView({
    super.key,
    required this.path,
    this.size,
    this.fit = BoxFit.cover,
  });

  final String path;

  final double? size;
  final BoxFit fit;

  bool get _isRemote => path.startsWith('http');

  @override
  Widget build(BuildContext context) {
    Widget broken(BuildContext c, Object e, StackTrace? s) => ColoredBox(
          color: Theme.of(c).colorScheme.surfaceContainerHighest,
          child: const Center(child: Icon(Icons.broken_image_outlined)),
        );

    final int? cache = size == null ? null : (size! * 3).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: _isRemote
            ? Image.network(path, fit: fit, cacheWidth: cache, errorBuilder: broken)
            : Image.file(File(path), fit: fit, cacheWidth: cache, errorBuilder: broken),
      ),
    );
  }
}

Future<void> showImageViewer(BuildContext context, String path) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 5,
              child: NoteImageView(path: path, fit: BoxFit.contain),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: 'Đóng',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}