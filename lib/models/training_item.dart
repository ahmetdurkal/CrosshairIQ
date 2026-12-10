/// Hata / çalışma kategorileri ve her biri için önerilen egzersizler.
enum TrainingCategory {
  crosshairPlacement('Nişan Yerleşimi', [
    'Prefire haritalarında (ör. Yprac) her köşeyi kafa hizasında temizle – 15 dk',
    'Deathmatch\'te nişanı hiç indirmeden kafa hizasında yürü – 10 dk',
    'Boş sunucuda ana haritanın yaygın açılarını tek tek kontrol et – 10 dk',
  ]),
  reaction('Hedefe Giriş / Reaksiyon', [
    'Aim Botz: 500 kill, sabit botlar, mümkün olan en hızlı tepki – 10 dk',
    'Aim trainer\'da reflex flick senaryosu – 3 x 60 sn',
    'Deathmatch: sadece ilk mermiyle öldürmeye odaklan – 10 dk',
  ]),
  correction('Düzeltme / Mikro Ayar', [
    'Aim Botz hareketli botlarda küçük düzeltme (micro-adjust) çalışması – 10 dk',
    'Aim trainer\'da tracking / micro-flick senaryosu – 3 x 60 sn',
    'Düşük hassasiyette 1v1 aim haritası – 10 dk',
  ]),
  spray('Atış / Sprey Kontrolü', [
    'Recoil haritasında AK-47 ve M4 sprey paterni – 10 dk',
    'Duvara ilk 5 mermi burst + reset çalışması – 5 dk',
    'Deathmatch: sadece tap/burst, full sprey yasak – 10 dk',
  ]),
  movement('Hareket / Counter-strafe', [
    'Counter-strafe: A-D arası dur ve tek atış (Aim Botz) – 10 dk',
    'Jiggle & shoulder peek pratiği boş sunucuda – 5 dk',
    'Deathmatch: her atıştan önce tamamen dur – 10 dk',
  ]);

  const TrainingCategory(this.label, this.suggestions);

  final String label;
  final List<String> suggestions;

  static TrainingCategory fromName(String? name) =>
      TrainingCategory.values.firstWhere(
        (e) => e.name == name,
        orElse: () => TrainingCategory.crosshairPlacement,
      );
}

/// Çalışma planındaki tek bir madde: tekrarlayan bir hata ve ona karşı egzersiz.
class TrainingItem {
  const TrainingItem({
    this.id,
    required this.title,
    this.description = '',
    required this.category,
    this.occurrences = 1,
    this.exercise = '',
    this.isCompleted = false,
    required this.createdAt,
  });

  final int? id;

  /// Hatanın kısa adı (ör. "Köşelerde nişan yerde kalıyor").
  final String title;
  final String description;
  final TrainingCategory category;

  /// Bu hatanın kaç kez tekrarlandığı.
  final int occurrences;

  /// Önerilen / seçilen egzersiz.
  final String exercise;
  final bool isCompleted;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'description': description,
        'category': category.name,
        'occurrences': occurrences,
        'exercise': exercise,
        // SQLite'ta bool yok; 0/1 olarak saklanır.
        'is_completed': isCompleted ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory TrainingItem.fromMap(Map<String, Object?> m) => TrainingItem(
        id: m['id'] as int?,
        title: m['title'] as String,
        description: (m['description'] as String?) ?? '',
        category: TrainingCategory.fromName(m['category'] as String?),
        occurrences: (m['occurrences'] as int?) ?? 1,
        exercise: (m['exercise'] as String?) ?? '',
        isCompleted: (m['is_completed'] as int?) == 1,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  TrainingItem copyWith({
    int? id,
    String? title,
    String? description,
    TrainingCategory? category,
    int? occurrences,
    String? exercise,
    bool? isCompleted,
  }) =>
      TrainingItem(
        id: id ?? this.id,
        title: title ?? this.title,
        description: description ?? this.description,
        category: category ?? this.category,
        occurrences: occurrences ?? this.occurrences,
        exercise: exercise ?? this.exercise,
        isCompleted: isCompleted ?? this.isCompleted,
        createdAt: createdAt,
      );
}
