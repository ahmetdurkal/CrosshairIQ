import '../models/fight_analysis.dart';
import '../models/stats.dart';
import '../utils/formatters.dart';

/// Analiz raporundaki 4 maddenin özet açıklamalarını çatışma verisinden üretir.
class AnalysisInsights {
  AnalysisInsights(this.duels) : stats = AimStats.from(duels);

  final List<FightAnalysis> duels;
  final AimStats stats;

  String get preAim {
    if (duels.isEmpty) return '—';
    final low = duels.where((d) => d.preAimOffsetY < -12).length;
    final r = Rating.offset(stats.avgOffset);
    final base = 'Ortalama başlangıç sapman ${stats.avgOffset.round()} px (${r.label.toLowerCase()}).';
    return low * 2 >= duels.length
        ? '$base Çatışmaların $low/${duels.length} tanesinde nişan kafa hizasının altındaydı; '
            'en büyük kazanç nişan yüksekliğini düzeltmekte.'
        : '$base Nişan yüksekliğin genel olarak tutarlı, yatay açı seçimine odaklan.';
  }

  String get timing {
    if (duels.isEmpty) return '—';
    final fast = duels.where((d) => d.timeToTargetMs <= 250).length;
    return 'Ortalama hedefe giriş süren ${stats.avgTimeMs.round()} ms. '
        '${duels.length} çatışmanın $fast tanesinde 250 ms altında kaldın.';
  }

  String get correction {
    if (duels.isEmpty) return '—';
    final big = duels.where((d) => d.correctionPx >= 20).length;
    return '${stats.cleanFlicks} çatışmada düzeltme gerekmedi (temiz flick). '
        '$big çatışmada 20 px üstü düzeltme yaptın; ortalama ${stats.avgCorrectionPx.round()} px.';
  }

  String get shot {
    if (duels.isEmpty) return '—';
    final misses = duels.where((d) => !d.isHit).toList();
    final moving = misses.where((d) => d.shotNote.contains('hareket')).length;
    return 'İlk atış isabet oranın ${Fmt.percent(stats.hitRate, digits: 0)} '
        '(${stats.hits}/${stats.total}).'
        '${moving > 0 ? ' Iskaların $moving tanesinde atış anında hareket ediyordun.' : ''}';
  }
}
