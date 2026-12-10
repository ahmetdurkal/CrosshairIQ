import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/image_storage.dart';
import '../theme/app_theme.dart';
import 'app_image.dart';
import 'dialogs.dart';

/// Görsel alanı: boşsa "Görsel ekle" yer tutucusu, doluysa görselin kendisi.
/// Dokununca Galeri / Kamera / Tam ekran / Kaldır seçenekleri açılır.
///
/// Seçilen görsel [ImageStorage] ile kalıcı klasöre kopyalanır ve
/// [onChanged] ile yeni **dosya adı** bildirilir (kaldırılınca `null`).
class ImagePickerSlot extends StatefulWidget {
  const ImagePickerSlot({
    super.key,
    required this.imageName,
    required this.onChanged,
    this.height = 170,
    this.label = 'Görsel ekle',
  });

  final String? imageName;
  final ValueChanged<String?> onChanged;
  final double height;
  final String label;

  @override
  State<ImagePickerSlot> createState() => _ImagePickerSlotState();
}

class _ImagePickerSlotState extends State<ImagePickerSlot> {
  final _picker = ImagePicker();
  bool _busy = false;

  Future<void> _pick(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final picked = await _picker.pickImage(
        source: source,
        // Web'de görsel veritabanına gömüldüğü için daha küçük tutulur.
        maxWidth: kIsWeb ? 1280 : 1920,
        imageQuality: 85,
      );
      if (picked == null) return; // Kullanıcı vazgeçti.
      final name = await ImageStorage.save(picked);
      // Seçim sırasında ekrandan çıkıldıysa dosyayı yetim bırakma.
      if (!mounted) {
        await ImageStorage.delete(name);
        return;
      }
      widget.onChanged(name);
    } catch (e) {
      // Örn. izin reddedildi veya simülatörde kamera yok.
      if (mounted) showSnack(context, 'Görsel alınamadı: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openOptions() {
    final hasImage = widget.imageName != null;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden seç'),
              onTap: () {
                Navigator.pop(ctx);
                _pick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Fotoğraf çek'),
              onTap: () {
                Navigator.pop(ctx);
                _pick(ImageSource.camera);
              },
            ),
            if (hasImage) ...[
              ListTile(
                leading: const Icon(Icons.fullscreen),
                title: const Text('Tam ekran görüntüle'),
                onTap: () {
                  Navigator.pop(ctx);
                  showImageFullscreen(context, widget.imageName!);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.loss),
                title: const Text('Görseli kaldır', style: TextStyle(color: AppColors.loss)),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onChanged(null);
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.imageName;
    return Material(
      color: AppColors.cardHigh,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: _busy ? null : _openOptions,
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: _busy
              ? const Center(child: CircularProgressIndicator(color: AppColors.accent))
              : name == null
                  ? _Placeholder(label: widget.label)
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        AppImage(name),
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.edit, size: 14),
                                SizedBox(width: 4),
                                Text('Değiştir', style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.add_photo_alternate_outlined,
          size: 34,
          color: AppColors.accent.withValues(alpha: 0.8),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        const Text('Galeri veya kamera', style: AppText.caption),
      ],
    );
  }
}
