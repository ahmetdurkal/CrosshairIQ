import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app.dart';
import 'services/image_storage.dart';

Future<void> main() async {
  // Plugin'leri (path_provider, sqflite) runApp'ten önce kullanabilmek için.
  WidgetsFlutterBinding.ensureInitialized();

  // Türkçe tarih biçimleri (ör. "12 Ara 2026").
  Intl.defaultLocale = 'tr_TR';
  await initializeDateFormatting('tr_TR');

  if (kIsWeb) {
    // Web önizlemesi: sqflite tarayıcıda çalışmaz; aynı API'yi sunan
    // WebAssembly tabanlı SQLite kullanılır (veriler IndexedDB'de kalıcıdır).
    databaseFactory = databaseFactoryFfiWeb;
  } else {
    // Analiz görsellerinin saklanacağı klasörü hazırla (yalnızca mobil).
    await ImageStorage.init();
  }

  // ProviderScope: tüm Riverpod provider'larının yaşadığı kök.
  runApp(const ProviderScope(child: CrosshairIQApp()));
}
