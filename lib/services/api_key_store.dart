import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// FACEIT API anahtarının saklandığı yer. Anahtar koda gömülmez:
///
/// 1. Derleme anında verilebilir:
///    `flutter run --dart-define=FACEIT_API_KEY=xxxx`
/// 2. Verilmezse kullanıcı uygulamada girer ve anahtar cihazın güvenli
///    deposuna (iOS Keychain / Android Keystore / web'de şifreli depolama)
///    yazılır.
class ApiKeyStore {
  ApiKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _storageKey = 'faceit_api_key';
  static const _envKey = String.fromEnvironment('FACEIT_API_KEY');

  final FlutterSecureStorage _storage;

  /// Anahtar --dart-define ile verildiyse kullanıcıdan istenmez.
  bool get hasEnvKey => _envKey.isNotEmpty;

  Future<String?> read() async {
    if (hasEnvKey) return _envKey;
    try {
      final v = await _storage.read(key: _storageKey);
      return (v == null || v.isEmpty) ? null : v;
    } catch (_) {
      // Bozuk/okunamayan depo: anahtar yokmuş gibi davran, kullanıcı yeniden girer.
      return null;
    }
  }

  Future<void> write(String key) => _storage.write(key: _storageKey, value: key);

  Future<void> delete() => _storage.delete(key: _storageKey);
}
