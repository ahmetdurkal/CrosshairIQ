import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/faceit_provider.dart';
import '../../providers/user_provider.dart';
import '../../services/faceit_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/section_card.dart';

/// FACEIT hesabını bağlama ekranı (uygulamanın giriş noktası).
///
/// Kullanıcı nickname'ini ve FACEIT Data API anahtarını girer. Anahtar
/// `--dart-define=FACEIT_API_KEY=...` ile verildiyse anahtar alanı gizlenir.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.initialNickname});
  final String? initialNickname;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nickname = TextEditingController(text: widget.initialNickname ?? '');
  final _apiKey = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  bool get _needsKeyField => !ref.read(apiKeyStoreProvider).hasEnvKey;

  @override
  void initState() {
    super.initState();
    // Daha önce kaydedilmiş anahtar varsa alanı doldur.
    ref.read(apiKeyStoreProvider).read().then((k) {
      if (k != null && mounted && _apiKey.text.isEmpty) _apiKey.text = k;
    });
  }

  @override
  void dispose() {
    _nickname.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final key = _needsKeyField
          ? _apiKey.text.trim()
          : (await ref.read(apiKeyStoreProvider).read())!;
      await ref.read(userProvider.notifier).connect(
            nickname: _nickname.text.trim(),
            apiKey: key,
          );
      // Başarılı: AuthGate otomatik olarak ana ekrana geçer.
    } on FaceitException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Beklenmeyen hata: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
              children: [
                const _Logo(),
                const SizedBox(height: 10),
                const Text(
                  'FACEIT istatistiklerin ve demo analizlerin tek yerde.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 32),
                SectionCard(
                  title: 'FACEIT hesabını bağla',
                  subtitle: 'Maçların ve istatistiklerin otomatik gelir.',
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _nickname,
                          enabled: !_loading,
                          autocorrect: false,
                          textInputAction:
                              _needsKeyField ? TextInputAction.next : TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'FACEIT nickname',
                            hintText: 'Profilindeki adın birebir aynısı',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: (v) {
                            final t = v?.trim() ?? '';
                            if (t.isEmpty) return 'Nickname zorunludur';
                            if (t.length < 2 || t.length > 32) return '2-32 karakter olmalı';
                            if (t.contains(' ')) return 'Nickname boşluk içeremez';
                            return null;
                          },
                          onFieldSubmitted: (_) => _needsKeyField ? null : _submit(),
                        ),
                        if (_needsKeyField) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _apiKey,
                            enabled: !_loading,
                            obscureText: _obscure,
                            autocorrect: false,
                            enableSuggestions: false,
                            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                            decoration: InputDecoration(
                              labelText: 'FACEIT Data API anahtarı',
                              prefixIcon: const Icon(Icons.key_outlined),
                              suffixIcon: IconButton(
                                tooltip: _obscure ? 'Göster' : 'Gizle',
                                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) {
                              final t = v?.trim() ?? '';
                              if (t.isEmpty) return 'API anahtarı zorunludur';
                              if (t.length < 20) return 'Anahtar çok kısa görünüyor';
                              return null;
                            },
                            onFieldSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: 8),
                          const _KeyHelp(),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          _ErrorBanner(message: _error!),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    Text('FACEIT\'e bağlanılıyor...'),
                                  ],
                                )
                              : const Text('Bağlan'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                const SectionHeader(title: 'Nasıl Çalışır?'),
                const SizedBox(height: 4),
                const _StepTile(
                  number: 1,
                  title: 'FACEIT\'i bağla',
                  body: 'Nickname\'ini gir; ELO, K/D, HS% ve son 30 maçın otomatik çekilir.',
                ),
                const _StepTile(
                  number: 2,
                  title: 'Demo ya da video yükle',
                  body: '.dem dosyası veya oyun kaydı yükle; çatışmaların 4 adımda analiz edilir.',
                ),
                const _StepTile(
                  number: 3,
                  title: 'Planını takip et',
                  body: 'Analiz sonuçlarına göre önerilen egzersizleri çalışma planına ekle.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyHelp extends StatelessWidget {
  const _KeyHelp();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: AppColors.textSecondary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'developers.faceit.com → App Studio → bir uygulama oluştur → '
              'API Keys bölümünden "Server side" anahtar al. '
              'Anahtar cihazın güvenli deposunda saklanır, koda yazılmaz.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.loss.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.loss.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.loss, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13, height: 1.35))),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 28)],
          ),
          child: const Icon(Icons.gps_fixed, size: 38, color: Colors.white),
        ),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'CROSSHAIR', style: AppText.display(32)),
            TextSpan(text: 'IQ', style: AppText.display(32, color: AppColors.accent)),
          ]),
        ),
      ],
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.number, required this.title, required this.body});
  final int number;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('$number', style: AppText.display(17, color: AppColors.accent)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(body,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
