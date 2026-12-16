/// Videodan kare çıkarma, dosya seçme ve analiz için yükleme: platform
/// bağımsız arayüz.
///
/// Gerçek uygulama derleme hedefine göre seçilir:
/// - Web: tarayıcının `<video>` + `<canvas>` öğeleri (media_web.dart)
/// - Mobil: video_thumbnail / video_player eklentileri (media_io.dart)
library;

export 'media_io.dart' if (dart.library.js_interop) 'media_web.dart'
    show openFrameSession, pickMediaFile, uploadForAnalysis;

/// [uploadForAnalysis] sonucu: HTTP durum kodu ve yanıt gövdesi.
class UploadResponse {
  const UploadResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;
}

/// Açık bir videodan istenen anlardaki kareleri alan oturum.
abstract class FrameSession {
  /// Videonun süresi (ms).
  int get durationMs;

  /// [ms] anındaki kareyi JPEG olarak saklar ve görsel referansını
  /// döndürür (bkz. `ImageStorage`). Kare alınamazsa null.
  Future<String?> capture(int ms);

  /// Geçici kaynakları (blob URL, geçici kopya dosya) bırakır.
  Future<void> close();
}
