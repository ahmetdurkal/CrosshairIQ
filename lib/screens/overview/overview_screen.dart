import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/faceit_match.dart';
import '../../models/user_profile.dart';
import '../../providers/analysis_provider.dart';
import '../../providers/faceit_provider.dart';
import '../../providers/map_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/charts.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/faceit_error_view.dart';
import '../../widgets/faceit_widgets.dart';
import '../../widgets/map_performance_tile.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/stat_card.dart';
import '../analysis/upload_screen.dart';
import '../maps/maps_screen.dart';
import '../matches/match_detail_screen.dart';

/// Genel Bakış: kartlar ve grafik tamamen FACEIT verisinden gelir.
class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(faceitOverviewProvider)
      ..invalidate(faceitMatchesProvider);
    await Future.wait([
      ref.read(faceitOverviewProvider.future),
      ref.read(faceitMatchesProvider.future),
    ]).catchError((_) => <Object>[]);
  }

  Future<void> _disconnect(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Hesap bağlantısını kaldır',
      message: 'FACEIT hesabın uygulamadan çıkarılır. Demo analizlerin ve çalışma planın cihazda kalır.',
      confirmLabel: 'Bağlantıyı kaldır',
      destructive: true,
    );
    if (ok) await ref.read(userProvider.notifier).disconnect();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider).valueOrNull;
    final overview = ref.watch(faceitOverviewProvider);
    final matches = ref.watch(faceitMatchesProvider);
    final tabs = ref.read(homeTabProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Genel Bakış'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: () => _refresh(ref),
          ),
          PopupMenuButton<String>(
            tooltip: 'Hesap',
            color: AppColors.cardHigh,
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'key') showApiKeyDialog(context, ref);
              if (v == 'logout') _disconnect(context, ref);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'key',
                child: Row(children: [
                  Icon(Icons.key_outlined, size: 20),
                  SizedBox(width: 10),
                  Text('API anahtarını güncelle'),
                ]),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Row(children: [
                  Icon(Icons.logout, size: 20, color: AppColors.loss),
                  SizedBox(width: 10),
                  Text('Bağlantıyı kaldır', style: TextStyle(color: AppColors.loss)),
                ]),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: overview.when(
        skipLoadingOnRefresh: false,
        loading: () => const _OverviewSkeleton(),
        error: (e, _) => FaceitErrorView(error: e, onRetry: () => _refresh(ref)),
        data: (data) {
          final s = data.stats;
          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () => _refresh(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                _ProfileHero(
                  user: user,
                  nickname: data.player.nickname,
                  avatar: data.player.avatar,
                  country: data.player.country,
                  level: data.player.skillLevel,
                  elo: data.player.elo,
                  recent: s.recentResults,
                ),
                const SizedBox(height: 16),
                StatGrid(children: [
                  StatCard(
                    label: 'Analiz Edilen Maç',
                    value: '${s.matches}',
                    icon: Icons.sports_esports,
                    caption: matches.valueOrNull == null
                        ? 'FACEIT CS2 toplamı'
                        : 'Son ${matches.valueOrNull!.length} maç detaylı',
                  ),
                  StatCard(
                    label: 'Ortalama HS%',
                    value: Fmt.percent(s.avgHs, digits: 0),
                    icon: Icons.person_pin_circle_outlined,
                    caption: 'Tüm maçlar',
                  ),
                  StatCard(
                    label: 'Win Rate',
                    value: Fmt.percent(s.winRate, digits: 0),
                    icon: Icons.emoji_events_outlined,
                    valueColor: s.winRate >= 50 ? AppColors.win : AppColors.loss,
                    caption: '${s.wins} galibiyet',
                  ),
                  StatCard(
                    label: 'K/D',
                    value: Fmt.decimal(s.kd),
                    icon: Icons.track_changes,
                    valueColor: s.kd >= 1 ? AppColors.win : AppColors.loss,
                    caption: 'Seri: ${s.currentWinStreak} · En uzun: ${s.longestWinStreak}',
                  ),
                ]),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'HS% Trendi',
                  subtitle: 'Son maçlar · kesikli çizgi = ortalama',
                  child: SizedBox(
                    height: 190,
                    child: matches.when(
                      loading: () => const Center(child: Skeleton(height: 150, radius: 12)),
                      error: (e, _) => const Center(
                        child: Text('Maç verisi alınamadı', style: AppText.caption),
                      ),
                      data: (list) => HsTrendChart(matches: list),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _UploadCta(onTap: () => openUpload(context)),
                const SizedBox(height: 8),
                const _MapsPreview(),
                SectionHeader(
                  title: 'Son Maçlar',
                  actionLabel: 'Tümü',
                  onAction: () => tabs.select(HomeTab.matches),
                ),
                ..._recentMatches(context, matches),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _recentMatches(BuildContext context, AsyncValue<List<FaceitMatch>> matches) {
    return matches.when(
      loading: () => [
        for (var i = 0; i < 3; i++)
          const Padding(padding: EdgeInsets.only(bottom: 10), child: SkeletonCard()),
      ],
      error: (e, _) => [
        const SectionCard(
          child: Text('Maç listesi yüklenemedi. Yukarıdan yenilemeyi dene.', style: AppText.caption),
        ),
      ],
      data: (list) => list.isEmpty
          ? [
              const SectionCard(
                child: Text('Henüz FACEIT CS2 maçın yok.', style: AppText.caption),
              ),
            ]
          : [
              for (final m in list.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: MatchTile(
                    match: m,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => MatchDetailScreen(matchId: m.matchId),
                    )),
                  ),
                ),
            ],
    );
  }
}

/// Avatar, seviye, ELO ve son form.
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.user,
    required this.nickname,
    required this.avatar,
    required this.country,
    required this.level,
    required this.elo,
    required this.recent,
  });

  final UserProfile? user;
  final String nickname;
  final String? avatar;
  final String? country;
  final int? level;
  final int? elo;
  final List<bool> recent;

  @override
  Widget build(BuildContext context) {
    final levelColor = faceitLevelColor(level);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.accent.withValues(alpha: 0.16), AppColors.card, AppColors.card],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlayerAvatar(nickname: nickname, url: avatar, size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$nickname ${countryFlag(country)}'.trim(),
                      style: AppText.display(24),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.bolt, size: 16, color: levelColor),
                        const SizedBox(width: 4),
                        Text(
                          elo == null ? 'ELO —' : '$elo ELO',
                          style: TextStyle(color: levelColor, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              LevelBadge(level: level, size: 50),
            ],
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Text('Son form', style: AppText.label),
                const SizedBox(width: 10),
                RecentForm(results: recent),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// En çok oynanan 3 harita; "Tümü" Harita Analizi ekranını açar.
class _MapsPreview extends ConsumerWidget {
  const _MapsPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(mapReportProvider).valueOrNull;
    if (report == null || report.isEmpty) return const SizedBox.shrink();
    final worst = report.worst;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Haritalar',
          actionLabel: 'Tümü',
          onAction: () => openMaps(context),
        ),
        if (worst != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'En zayıf haritan ${worst.map}: kazanma oranın genel ortalamanın '
              '${worst.winRateDiff!.abs().round()} puan altında.',
              style: AppText.caption,
            ),
          ),
        for (final p in report.maps.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MapPerformanceTile(perf: p, onTap: () => openMapDetail(context, p.map)),
          ),
      ],
    );
  }
}

class _UploadCta extends ConsumerWidget {
  const _UploadCta({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(analysesProvider).valueOrNull?.length ?? 0;
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.accent.withValues(alpha: 0.45)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.upload_file, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Demo veya video yükle',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 3),
                    Text(
                      count == 0
                          ? '.dem ya da oyun kaydından aim analizi çıkar'
                          : '$count analiz yapıldı · yenisini başlat',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const Skeleton(height: 110, radius: 16),
        const SizedBox(height: 16),
        for (var r = 0; r < 2; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (var c = 0; c < 2; c++) ...[
                  if (c == 1) const SizedBox(width: 10),
                  const Expanded(child: Skeleton(height: 96, radius: 14)),
                ],
              ],
            ),
          ),
        const SizedBox(height: 6),
        const Skeleton(height: 240, radius: 14),
      ],
    );
  }
}
