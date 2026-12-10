import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/image_storage.dart';
import '../theme/app_theme.dart';

/// Bir görsel referansını (mobilde dosya adı, web'de data URI) gösterir.
/// Bkz. [ImageStorage].
class AppImage extends StatelessWidget {
  const AppImage(this.ref, {super.key, this.fit = BoxFit.cover});

  final String ref;
  final BoxFit fit;

  // Data URI'lerin base64 çözümü pahalı; aynı görsel her build'de yeniden
  // çözülmesin diye MemoryImage nesneleri saklanır. (MemoryImage, Flutter'ın
  // görsel önbelleğinde nesne kimliğiyle eşleşir.)
  static final _memory = <String, MemoryImage>{};

  static ImageProvider providerFor(String ref) {
    if (ImageStorage.isDataUri(ref)) {
      return _memory.putIfAbsent(ref, () {
        if (_memory.length > 120) _memory.remove(_memory.keys.first);
        final comma = ref.indexOf(',');
        return MemoryImage(base64Decode(ref.substring(comma + 1)));
      });
    }
    return FileImage(ImageStorage.fileFor(ref));
  }

  @override
  Widget build(BuildContext context) {
    return Image(
      image: providerFor(ref),
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const ColoredBox(
        color: AppColors.cardHigh,
        child: Center(child: Icon(Icons.broken_image_outlined, color: AppColors.textSecondary)),
      ),
    );
  }
}

/// Tam ekran görsel; [caption] altta gösterilir. Yakınlaştırılabilir.
Future<void> showImageFullscreen(
  BuildContext context,
  String ref, {
  String? title,
  String? caption,
}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: title == null ? null : Text(title)),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 5,
              child: Center(child: AppImage(ref, fit: BoxFit.contain)),
            ),
          ),
          if (caption != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Text(caption, style: const TextStyle(height: 1.45)),
              ),
            ),
        ],
      ),
    ),
  ));
}
