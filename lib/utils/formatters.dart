import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';

/// Tarih ve sayı biçimlendirme (Türkçe).
abstract final class Fmt {
  static final _date = DateFormat('d MMM yyyy', 'tr_TR');
  static final _dateLong = DateFormat('d MMMM yyyy, EEEE', 'tr_TR');
  static final _short = DateFormat('d/M', 'tr_TR');

  static String date(DateTime d) => _date.format(d);
  static String dateLong(DateTime d) => _dateLong.format(d);
  static String dayMonth(DateTime d) => _short.format(d);

  /// Türkçede yüzde işareti sayıdan önce yazılır: %45,2
  static String percent(double v, {int digits = 1}) =>
      '%${v.toStringAsFixed(digits).replaceAll('.', ',')}';

  static String decimal(double v, {int digits = 2}) =>
      v.toStringAsFixed(digits).replaceAll('.', ',');

  static final _time = DateFormat('HH:mm', 'tr_TR');

  /// "Bugün 21:40", "Dün 18:05", "3 gün önce", sonra normal tarih.
  static String relative(DateTime d, {DateTime? now}) {
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    final days = today.difference(DateUtils.dateOnly(d)).inDays;
    if (days == 0) return 'Bugün ${_time.format(d)}';
    if (days == 1) return 'Dün ${_time.format(d)}';
    if (days > 1 && days < 7) return '$days gün önce';
    return date(d);
  }

  /// 734003200 -> "700,0 MB"
  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB'];
    var v = bytes / 1024;
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${decimal(v, digits: 1)} ${units[i]}';
  }
}

/// Metrik değerlendirmesi (İyi / Orta / Zayıf) ve renk karşılığı.
enum Rating {
  good('İyi', AppColors.win),
  medium('Orta', AppColors.warning),
  poor('Zayıf', AppColors.loss);

  const Rating(this.label, this.color);
  final String label;
  final Color color;

  /// Başlangıç nişanı sapması (1080p referans px; 1° ≈ 12,6 px):
  /// 0-40 (≈3°) iyi, 40-120 (≈9,5°) orta, üstü zayıf.
  static Rating offset(double px) =>
      px <= 40 ? good : (px <= 120 ? medium : poor);

  /// Hedefe giriş süresi (ms): 0-250 iyi, 250-400 orta, 400+ zayıf.
  static Rating timing(num ms) => ms <= 250 ? good : (ms <= 400 ? medium : poor);
}
