import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Yükleniyor görünümü.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.accent),
          if (message != null) ...[
            const SizedBox(height: 12),
            Text(message!, style: AppText.caption),
          ],
        ],
      ),
    );
  }
}

/// Hata görünümü + "Tekrar dene" butonu.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.details,
    this.onRetry,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.error_outline,
  });

  final String message;
  final String? details;
  final VoidCallback? onRetry;

  /// İkincil eylem (ör. "Anahtarı güncelle").
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.loss.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.loss, size: 34),
            ),
            const SizedBox(height: 4),
            const SizedBox(height: 12),
            Text(message, style: AppText.sectionTitle, textAlign: TextAlign.center),
            if (details != null) ...[
              const SizedBox(height: 6),
              Text(
                details!,
                style: AppText.caption,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (onRetry != null || onAction != null) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  if (onRetry != null)
                    OutlinedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tekrar dene'),
                    ),
                  if (onAction != null)
                    FilledButton(
                      onPressed: onAction,
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                      child: Text(actionLabel ?? 'Devam'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Liste boşken gösterilen yönlendirici görünüm.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.accent, size: 36),
            ),
            const SizedBox(height: 16),
            Text(title, style: AppText.display(22), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              message,
              style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
