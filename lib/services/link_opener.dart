import 'package:url_launcher/url_launcher.dart';

/// Bağlantıyı dış uygulamada açar (mobilde Steam uygulaması / tarayıcı,
/// web'de yeni sekme). Açılamazsa false.
Future<bool> openExternal(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
  } catch (_) {
    return false;
  }
}
