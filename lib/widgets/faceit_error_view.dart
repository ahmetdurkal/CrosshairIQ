import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/faceit_provider.dart';
import '../services/faceit_api.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'state_views.dart';

/// FACEIT hatalarını türüne göre gösterir: yetki hatasında "Anahtarı güncelle",
/// ağ hatasında "Tekrar dene".
class FaceitErrorView extends ConsumerWidget {
  const FaceitErrorView({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fe = error is FaceitException ? error as FaceitException : null;
    final isAuth = fe?.isAuthError ?? false;
    return ErrorView(
      icon: isAuth ? Icons.key_off_outlined : Icons.cloud_off_outlined,
      message: isAuth ? 'FACEIT erişimi reddedildi' : 'FACEIT verisi alınamadı',
      details: fe?.message ?? '$error',
      onRetry: onRetry,
      actionLabel: isAuth ? 'Anahtarı güncelle' : null,
      onAction: isAuth ? () => showApiKeyDialog(context, ref) : null,
    );
  }
}

/// API anahtarını değiştirme penceresi. Kaydedilince tüm FACEIT verileri
/// yeni anahtarla yeniden çekilir.
Future<void> showApiKeyDialog(BuildContext context, WidgetRef ref) async {
  if (ref.read(apiKeyStoreProvider).hasEnvKey) {
    showSnack(context, 'Anahtar derleme ayarından (--dart-define) geliyor.', isError: true);
    return;
  }
  final controller = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final key = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      title: Text('API anahtarını güncelle', style: AppText.display(22)),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
          decoration: const InputDecoration(
            labelText: 'FACEIT Data API anahtarı',
            prefixIcon: Icon(Icons.key_outlined),
          ),
          validator: (v) => (v ?? '').trim().length < 20 ? 'Geçerli bir anahtar girin' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç', style: TextStyle(color: AppColors.textSecondary)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(ctx, controller.text.trim());
          },
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (key == null) return;
  await ref.read(apiKeyProvider.notifier).save(key);
  ref
    ..invalidate(faceitOverviewProvider)
    ..invalidate(faceitMatchesProvider);
  if (context.mounted) showSnack(context, 'API anahtarı güncellendi');
}
