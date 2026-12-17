import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/faceit_match.dart';
import '../../providers/faceit_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/faceit_error_view.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/state_views.dart';
import '../maps/maps_screen.dart';
import 'match_detail_screen.dart';

/// Sonuç filtresi.
enum _Filter { all, wins, losses }

/// FACEIT'ten gelen son 30 CS2 maçı.
class MatchesScreen extends ConsumerStatefulWidget {
  const MatchesScreen({super.key});

  @override
  ConsumerState<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends ConsumerState<MatchesScreen> {
  _Filter _filter = _Filter.all;

  Future<void> _refresh() async {
    ref.invalidate(faceitMatchesProvider);
    try {
      await ref.read(faceitMatchesProvider.future);
    } catch (_) {
      // Hata ekranda gösterilir.
    }
  }

  List<FaceitMatch> _apply(List<FaceitMatch> list) => switch (_filter) {
        _Filter.all => list,
        _Filter.wins => list.where((m) => m.won == true).toList(),
        _Filter.losses => list.where((m) => m.won == false).toList(),
      };

  @override
  Widget build(BuildContext context) {
    final matches = ref.watch(faceitMatchesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Maçlar'),
        actions: [
          IconButton(
            tooltip: 'Harita Analizi',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => openMaps(context),
          ),
          IconButton(tooltip: 'Yenile', icon: const Icon(Icons.refresh), onPressed: _refresh),
          const SizedBox(width: 4),
        ],
      ),
      body: matches.when(
        skipLoadingOnRefresh: false,
        loading: () => const SkeletonList(count: 7),
        error: (e, _) => FaceitErrorView(error: e, onRetry: _refresh),
        data: (all) {
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.sports_esports_outlined,
              title: 'Henüz CS2 maçın yok',
              message: 'FACEIT\'te oynadığın CS2 maçları burada otomatik listelenir.',
            );
          }
          final wins = all.where((m) => m.won == true).length;
          final losses = all.where((m) => m.won == false).length;
          final list = _apply(all);

          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: list.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        _FilterChip(
                          label: 'Tümü ${all.length}',
                          selected: _filter == _Filter.all,
                          onTap: () => setState(() => _filter = _Filter.all),
                        ),
                        _FilterChip(
                          label: 'G $wins',
                          color: AppColors.win,
                          selected: _filter == _Filter.wins,
                          onTap: () => setState(() => _filter = _Filter.wins),
                        ),
                        _FilterChip(
                          label: 'M $losses',
                          color: AppColors.loss,
                          selected: _filter == _Filter.losses,
                          onTap: () => setState(() => _filter = _Filter.losses),
                        ),
                      ],
                    ),
                  );
                }
                final m = list[i - 1];
                return MatchTile(
                  match: m,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => MatchDetailScreen(matchId: m.matchId),
                  )),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = AppColors.accent,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? color.withValues(alpha: 0.16) : AppColors.card,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? color.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
