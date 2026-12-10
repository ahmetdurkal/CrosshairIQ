import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Analiz görsellerinin (videodan alınan kareler + elle eklenen fotoğraflar)
/// kalıcı olarak saklandığı yer.
///
/// Veritabanına yazılan değer bir **görsel referansıdır**:
/// - Mobil: `<documents>/analysis_images/` altındaki **dosya adı**.
///   (image_picker'ın verdiği dosya geçici klasördedir ve silinebilir; bu
///   yüzden kopyalanır.)
/// - Web: dosya sistemi olmadığı için görselin kendisi
///   `data:image/jpeg;base64,...` biçiminde saklanır (IndexedDB'deki SQLite).
///
/// Ekranlarda bu referans `AppImage` widget'ı ile gösterilir.
abstract final class ImageStorage {
  static Directory? _dir;

  /// Artık her platformda desteklenir (web'de data URI ile).
  static bool get isSupported => true;

  /// Referans, görselin kendisini mi taşıyor (web)?
  static bool isDataUri(String ref) => ref.startsWith('data:');

  /// `main()` içinde uygulama açılırken bir kez çağrılır (yalnızca mobil).
  static Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'analysis_images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    _dir = dir;
  }

  static Directory get _directory {
    final dir = _dir;
    if (dir == null) {
      throw StateError('ImageStorage.init() çağrılmadan kullanıldı.');
    }
    return dir;
  }

  /// Dosya adından tam dosya yolunu üretir (yalnızca mobil).
  static File fileFor(String name) => File(p.join(_directory.path, name));

  static String _newName(String ext) => 'img_${DateTime.now().microsecondsSinceEpoch}$ext';

  /// Seçilen görseli kalıcı hale getirir, görsel referansını döndürür.
  static Future<String> save(XFile picked) async {
    if (kIsWeb) {
      final mime = picked.mimeType ?? 'image/jpeg';
      return 'data:$mime;base64,${base64Encode(await picked.readAsBytes())}';
    }
    final ext = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
    final name = _newName(ext);
    await picked.saveTo(fileFor(name).path);
    return name;
  }

  /// Ham JPEG baytlarını (ör. videodan alınan kare) saklar.
  static Future<String> saveJpeg(Uint8List bytes) async {
    if (kIsWeb) return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    final name = _newName('.jpg');
    await fileFor(name).writeAsBytes(bytes, flush: true);
    return name;
  }

  /// Görseli siler. Data URI'lerin silinecek dosyası yoktur; satır silinince
  /// görsel de gider. Dosya yoksa ya da silinemezse sessizce geçer.
  static Future<void> delete(String? ref) async {
    if (ref == null || kIsWeb || isDataUri(ref)) return;
    try {
      final file = fileFor(ref);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Silinemeyen bir görsel uygulamanın çalışmasını etkilemez.
    }
  }

  static Future<void> deleteAll(Iterable<String> refs) => Future.wait(refs.map(delete));
}
