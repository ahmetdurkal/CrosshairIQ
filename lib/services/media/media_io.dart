import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../demo_analyzer.dart';
import '../image_storage.dart';
import 'frame_session.dart';

/// Mobil dosya seçici (file_picker). Vazgeçilirse null.
Future<UploadedFile?> pickMediaFile() async {
  // FileType.any: iOS ".dem" uzantısını özel tip olarak tanımadığı için
  // uzantı filtresini kendimiz uyguluyoruz.
  final picked = await FilePicker.pickFile(
    type: FileType.any,
    dialogTitle: 'Demo veya video seç',
  );
  if (picked == null) return null;
  final size = picked.lengthSync() ?? await picked.length() ?? 0;
  return UploadedFile(name: picked.name, sizeBytes: size, handle: picked);
}

/// Videoyu multipart (alan adı "file") olarak [url]'e akış halinde gönderir.
Future<UploadResponse> uploadForAnalysis(
  UploadedFile file,
  Uri url, {
  void Function(double fraction)? onProgress,
}) async {
  final handle = file.handle;
  if (handle is! PlatformFile) throw StateError('dosya içeriği yok');
  final source = handle.path != null ? File(handle.path!).openRead() : handle.readAsByteStream();
  final total = file.sizeBytes;
  var sent = 0;
  final counted = source.map((chunk) {
    sent += chunk.length;
    if (total > 0) onProgress?.call((sent / total).clamp(0, 1).toDouble());
    return chunk;
  });
  final request = http.MultipartRequest('POST', url)
    ..files.add(http.MultipartFile('file', counted, total, filename: file.name));
  final response = await http.Response.fromStream(
    await request.send().timeout(const Duration(minutes: 15)),
  );
  return UploadResponse(response.statusCode, response.body);
}

/// Seçilen videoyu kare çıkarmak için açar. Açılamazsa null.
Future<FrameSession?> openFrameSession(UploadedFile file) async {
  final handle = file.handle;
  if (handle is! PlatformFile) return null;

  // Android'de seçici bazen yerel yol yerine content:// adresi verir.
  // Bu durumda video geçici klasöre kopyalanır.
  var path = handle.path;
  File? tempCopy;
  if (path == null) {
    final dir = await getTemporaryDirectory();
    tempCopy = File(p.join(dir.path, 'ciq_${DateTime.now().microsecondsSinceEpoch}_${file.name}'));
    final sink = tempCopy.openWrite();
    await sink.addStream(handle.readAsByteStream());
    await sink.close();
    path = tempCopy.path;
  }

  // Süreyi video_player ile öğren (video_thumbnail süre vermiyor).
  final controller = VideoPlayerController.file(File(path));
  try {
    await controller.initialize();
    final ms = controller.value.duration.inMilliseconds;
    if (ms <= 0) throw StateError('süre yok');
    return _IoFrameSession(path, ms, tempCopy);
  } catch (_) {
    await tempCopy?.delete().catchError((_) => tempCopy!);
    return null;
  } finally {
    await controller.dispose();
  }
}

class _IoFrameSession implements FrameSession {
  _IoFrameSession(this._path, this.durationMs, this._tempCopy);

  final String _path;
  final File? _tempCopy;

  @override
  final int durationMs;

  @override
  Future<String?> capture(int ms) async {
    try {
      final bytes = await VideoThumbnail.thumbnailData(
        video: _path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 640,
        timeMs: ms,
        quality: 72,
      );
      if (bytes == null || bytes.isEmpty) return null;
      return await ImageStorage.saveJpeg(bytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    try {
      await _tempCopy?.delete();
    } catch (_) {}
  }
}
