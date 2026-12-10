import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/faceit_match.dart';
import '../../providers/analysis_provider.dart';
import '../../providers/faceit_provider.dart';
import '../../providers/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/faceit_error_view.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import '../../widgets/skeleton.dart';
import '../analysis/analysis_result_screen.dart';
import '../analysis/upload_screen.dart';

/// FACEIT maç detayı: özet, oyuncunun performansı ve iki takımın skor tablosu.
class MatchDetailScreen extends ConsumerWidget {
  const MatchDetailScreen({super.key, required this.matchId});
  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = ref.watch(faceitMatchByIdProvider(matchId));
    final detail = ref.watch(faceitMatchDetailProvider(matchId));
    final playerId = ref.watch(userProvider).valueOrNull?.playerId;
    final analyses = ref.watch(analysesForMatchProvider(matchId));

    return Scaffold(
      appBar: AppBar(title: const Text('Maç Detayı')),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () async => ref.invalidate(faceitMatchDetailProvider(matchId)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (match != null) _Header(match: match, mapOverride: detail.valueOrNull?.map),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => openUpload(context, match: match),
              icon: const Icon(Icons.upload_file),
              label: const Text('Bu maçın demosunu yükle'),
            ),
            if (analyses.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionHeader(title: 'Bu maçın analizleri'),
              for (final a in analyses)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SectionCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => AnalysisResultScreen(analysisId: a.id!),
                    )),
                    child: Row(
                      children: [
                        const Icon(Icons.analytics_outlined, color: AppColors.accent),
                        const SizedBox(width: 10),
                        Expanded(child: Text(a.fileName, overflow: TextOverflow.ellipsis)),
                        Text('${a.overallScore}', style: AppText.display(20)),
                        const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            const SectionHeader(title: 'Skor Tablosu'),
            detail.when(
              loading: () => const Column(children: [
                Skeleton(height: 220, radius: 14),
                SizedBox(height: 10),
                Skeleton(height: 220, radius: 14),
              ]),
              error: (e, _) => SizedBox(
                height: 320,
                child: FaceitErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(faceitMatchDetailProvider(matchId)),
                ),
              ),
              data: (d) => d.teams.isEmpty
                  ? const SectionCard(
                      child: Text('Bu maç için skor tablosu yok (iptal edilmiş olabilir).',
                          style: AppText.caption),
                    )
                  : Column(
                      children: [
                        for (final t in d.teams)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _TeamTable(team: t, highlightPlayerId: playerId),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.match, this.mapOverride});
  final FaceitMatch match;
  final String? mapOverride;

  @override
  Widget build(BuildContext context) {
    final color = match.won == null
        ? AppColors.textSecondary
        : (match.won! ? AppColors.win : AppColors.loss);
    final map = (match.map == 'Bilinmiyor' ? mapOverride : null) ?? match.map;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.15), AppColors.card],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MapBadge(map: map, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(map, style: AppText.display(26)),
                    Text(Fmt.dateLong(match.date), style: AppText.caption),
                    if (match.competition.isNotEmpty)
                      Text(match.competition, style: AppText.caption),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(match.scoreText, style: AppText.display(30, color: color)),
                  if (match.won != null) ResultBadge(won: match.won!, compact: false),
                ],
              ),
            ],
          ),
          if (match.hasPlayerStats) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),
            Row(
              children: [
                _Metric(label: 'Kill', value: '${match.kills}'),
                _Metric(label: 'Ölüm', value: '${match.deaths}'),
                _Metric(label: 'Asist', value: '${match.assists ?? '—'}'),
                _Metric(
                  label: 'K/D',
                  value: match.kd == null ? '—' : Fmt.decimal(match.kd!),
                  color: (match.kd ?? 0) >= 1 ? AppColors.win : AppColors.loss,
                ),
                _Metric(
                  label: 'HS',
                  value: match.hsPercent == null ? '—' : Fmt.percent(match.hsPercent!, digits: 0),
                  color: AppColors.accent,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: AppText.display(21, color: color ?? AppColors.textPrimary)),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption),
        ],
      ),
    );
  }
}

/// Tek takımın skor tablosu. Kullanıcının satırı turuncu vurgulanır.
class _TeamTable extends StatelessWidget {
  const _TeamTable({required this.team, this.highlightPlayerId});
  final FaceitTeamStats team;
  final String? highlightPlayerId;

  static const _cols = ['K', 'D', 'A', 'K/D', 'HS%', 'ADR'];

  @override
  Widget build(BuildContext context) {
    final color = team.won ? AppColors.win : AppColors.loss;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            color: color.withValues(alpha: 0.08),
            child: Row(
              children: [
                Expanded(
                  child: Text(team.name, style: AppText.display(18), overflow: TextOverflow.ellipsis),
                ),
                Text('${team.finalScore ?? '—'}', style: AppText.display(22, color: color)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Row(
              children: [
                const Expanded(child: Text('Oyuncu', style: AppText.label)),
                for (final c in _cols)
                  SizedBox(width: 36, child: Text(c, style: AppText.label, textAlign: TextAlign.right)),
              ],
            ),
          ),
          for (final p in team.players)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              color: p.playerId == highlightPlayerId
                  ? AppColors.accent.withValues(alpha: 0.12)
                  : null,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      p.nickname,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: p.playerId == highlightPlayerId ? FontWeight.w700 : FontWeight.w500,
                        color: p.playerId == highlightPlayerId ? AppColors.accent : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  _cell('${p.kills ?? '—'}'),
                  _cell('${p.deaths ?? '—'}'),
                  _cell('${p.assists ?? '—'}'),
                  _cell(p.kd == null ? '—' : p.kd!.toStringAsFixed(2),
                      color: (p.kd ?? 0) >= 1 ? AppColors.win : AppColors.loss),
                  _cell(p.hsPercent == null ? '—' : '${p.hsPercent!.round()}'),
                  _cell(p.adr == null ? '—' : '${p.adr!.round()}'),
                ],
              ),
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _cell(String v, {Color? color}) => SizedBox(
        width: 36,
        child: Text(
          v,
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 12.5, color: color ?? AppColors.textPrimary),
        ),
      );
}
