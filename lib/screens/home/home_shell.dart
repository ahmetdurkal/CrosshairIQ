import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/navigation_provider.dart';
import '../../theme/app_theme.dart';
import '../analysis/analysis_hub_screen.dart';
import '../matches/matches_screen.dart';
import '../overview/overview_screen.dart';
import '../training/training_screen.dart';

/// Alt navigasyonlu ana iskelet. IndexedStack sayesinde sekmeler arası
/// geçişte her sekmenin kaydırma konumu ve durumu korunur.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(homeTabProvider);
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: const [
          OverviewScreen(),
          MatchesScreen(),
          AnalysisHubScreen(),
          TrainingScreen(),
        ],
      ),
      // Üstte ince bir ayırıcı çizgi ile daha temiz bir alt navigasyon.
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: ref.read(homeTabProvider.notifier).select,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Genel Bakış',
            ),
            NavigationDestination(
              icon: Icon(Icons.sports_esports_outlined),
              selectedIcon: Icon(Icons.sports_esports),
              label: 'Maçlar',
            ),
            NavigationDestination(
              icon: Icon(Icons.gps_not_fixed),
              selectedIcon: Icon(Icons.gps_fixed),
              label: 'Aim Analizi',
            ),
            NavigationDestination(
              icon: Icon(Icons.fitness_center_outlined),
              selectedIcon: Icon(Icons.fitness_center),
              label: 'Çalışma Planı',
            ),
          ],
        ),
      ),
    );
  }
}
