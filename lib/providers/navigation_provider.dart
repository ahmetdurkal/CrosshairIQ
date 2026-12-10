import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Alt navigasyonda seçili sekme. Başka ekranlardan da sekme değiştirmek
/// için (ör. Genel Bakış'taki "Tümü" butonu) provider olarak tutulur.
class HomeTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}

final homeTabProvider = NotifierProvider<HomeTabNotifier, int>(HomeTabNotifier.new);

/// Sekme indeksleri.
abstract final class HomeTab {
  static const overview = 0;
  static const matches = 1;
  static const analysis = 2;
  static const training = 3;
}
