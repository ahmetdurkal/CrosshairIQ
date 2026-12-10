import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/faceit_provider.dart';
import 'providers/user_provider.dart';
import 'screens/auth/connect_screen.dart';
import 'screens/home/home_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/state_views.dart';

class CrosshairIQApp extends StatelessWidget {
  const CrosshairIQApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CrosshairIQ',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      // Tarih seçici, "Kopyala/Yapıştır" vb. sistem metinleri de Türkçe olsun.
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const AuthGate(),
    );
  }
}

/// Bağlantı durumuna göre Bağlan ekranını ya da ana uygulamayı gösterir.
/// Hem kayıtlı FACEIT profili hem de API anahtarı gerekir; biri eksikse
/// (ör. anahtar silindiyse) kullanıcı Bağlan ekranına yönlendirilir.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    final key = ref.watch(apiKeyProvider);

    if (user.isLoading || key.isLoading) {
      return const Scaffold(body: LoadingView(message: 'CrosshairIQ yükleniyor...'));
    }
    if (user.hasError) {
      return Scaffold(
        body: ErrorView(
          message: 'Veritabanı açılamadı',
          details: '${user.error}',
          onRetry: () => ref.invalidate(userProvider),
        ),
      );
    }
    final profile = user.valueOrNull;
    if (profile == null || key.valueOrNull == null) {
      return ConnectScreen(initialNickname: profile?.nickname);
    }
    return const HomeShell();
  }
}
