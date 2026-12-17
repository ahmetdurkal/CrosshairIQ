import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../demo_analyzer.dart';
import 'frame_session.dart';

/// Web dosya seçici. Tarayıcının `File` nesnesi olduğu gibi saklanır; böylece
/// büyük bir video belleğe kopyalanmadan doğrudan `<video>` öğesine verilebilir.
Future<UploadedFile?> pickMediaFile() {
  final completer = Completer<UploadedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = [
      ...DemoAnalyzer.demoExtensions,
      ...DemoAnalyzer.videoExtensions,
    ].map((e) => '.$e').join(',')
    ..style.display = 'none';

  void finish(UploadedFile? f) {
    if (!completer.isCompleted) completer.complete(f);
    input.remove();
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final f = input.files?.item(0);
      finish(f == null ? null : UploadedFile(name: f.name, sizeBytes: f.size, handle: f));
    }).toJS,
  );
  // Kullanıcı pencereyi kapatırsa (Chrome 113+).
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);

  web.document.body!.append(input);
  input.click();
  return completer.future;
}

/// Videoyu multipart (alan adı "file") olarak [url]'e gönderir. Tarayıcının
/// `File` nesnesi doğrudan gönderilir; büyük video belleğe kopyalanmaz.
Future<UploadResponse> uploadForAnalysis(
  UploadedFile file,
  Uri url, {
  void Function(double fraction)? onProgress,
}) {
  final raw = file.handle;
  if (raw == null) throw StateError('dosya içeriği yok');
  final completer = Completer<UploadResponse>();
  final xhr = web.XMLHttpRequest()
    ..open('POST', url.toString())
    // Yükleme + analiz için üst sınır (uzun videolar dakikalar sürebilir).
    ..timeout = 15 * 60 * 1000;
  xhr.upload.addEventListener(
    'progress',
    ((web.ProgressEvent e) {
      if (e.lengthComputable && e.total > 0) onProgress?.call(e.loaded / e.total);
    }).toJS,
  );
  xhr.addEventListener(
    'load',
    ((web.Event _) => completer.complete(UploadResponse(xhr.status, xhr.responseText))).toJS,
  );
  for (final type in ['error', 'timeout', 'abort']) {
    xhr.addEventListener(
      type,
      ((web.Event _) {
        if (!completer.isCompleted) completer.completeError(StateError('yükleme başarısız ($type)'));
      }).toJS,
    );
  }
  final form = web.FormData()..append('file', raw as web.File, file.name);
  xhr.send(form);
  return completer.future;
}

/// Videoyu gizli bir `<video>` öğesine yükler. Tarayıcı bu formatı
/// oynatamıyorsa (ör. bazı .mkv / .avi dosyaları) null döner.
Future<FrameSession?> openFrameSession(UploadedFile file) async {
  // handle web'de her zaman pickMediaFile'ın sakladığı tarayıcı File nesnesidir.
  final raw = file.handle;
  if (raw == null) return null;
  final handle = raw as web.File;

  final url = web.URL.createObjectURL(handle);
  final video = web.HTMLVideoElement()
    ..muted = true
    ..preload = 'auto'
    ..crossOrigin = 'anonymous';
  video.setAttribute('playsinline', '');

  try {
    final loaded = Completer<void>();
    video.addEventListener('loadeddata', ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete();
    }).toJS);
    video.addEventListener('error', ((web.Event _) {
      if (!loaded.isCompleted) loaded.completeError(StateError('video açılamadı'));
    }).toJS);
    video.src = url;
    await loaded.future.timeout(const Duration(seconds: 20));

    final seconds = video.duration;
    if (!seconds.isFinite || seconds <= 0 || video.videoWidth == 0) {
      throw StateError('süre okunamadı');
    }
    return _WebFrameSession(video, url, (seconds * 1000).round());
  } catch (_) {
    web.URL.revokeObjectURL(url);
    return null;
  }
}

class _WebFrameSession implements FrameSession {
  _WebFrameSession(this._video, this._url, this.durationMs);

  final web.HTMLVideoElement _video;
  final String _url;

  /// Kareler bu genişliğe küçültülür (veritabanında yer kaplamasın).
  static const _maxWidth = 640;

  @override
  final int durationMs;

  @override
  Future<String?> capture(int ms) async {
    try {
      final seeked = Completer<void>();
      final listener = ((web.Event _) {
        if (!seeked.isCompleted) seeked.complete();
      }).toJS;
      _video.addEventListener('seeked', listener);
      _video.currentTime = ms / 1000;
      await seeked.future.timeout(const Duration(seconds: 8));
      _video.removeEventListener('seeked', listener);

      final vw = _video.videoWidth;
      final vh = _video.videoHeight;
      if (vw == 0 || vh == 0) return null;
      final w = vw > _maxWidth ? _maxWidth : vw;
      final h = (vh * w / vw).round();
      final canvas = web.HTMLCanvasElement()
        ..width = w
        ..height = h;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
      ctx.drawImage(_video, 0, 0, w, h);
      // Doğrudan data URI: web'de görsel referansı zaten bu biçimde.
      return canvas.toDataURL('image/jpeg', 0.72.toJS);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    _video
      ..pause()
      ..removeAttribute('src')
      ..load();
    web.URL.revokeObjectURL(_url);
  }
}
