import 'training_item.dart';

/// CS2 için Steam Atölyesi (Workshop) antrenman haritası.
///
/// Kimlikler Steam'in GetPublishedFileDetails API'siyle doğrulandı
/// (Aralık 2026: hepsi CS2 / app 730, yayında). Önizleme görselleri Steam'in
/// sunucusundan gelir; harita güncellenince adres değişebilir, bu yüzden
/// arayüz görsel yüklenemezse simgeye düşer.
class WorkshopMap {
  const WorkshopMap({
    required this.id,
    required this.name,
    required this.focus,
    required this.summary,
    required this.drill,
    required this.previewUrl,
  });

  final String id;
  final String name;

  /// Haritanın en çok işe yaradığı alanlar.
  final List<TrainingCategory> focus;

  /// Haritanın ne olduğu (tek cümle).
  final String summary;

  /// Bu haritada önerilen çalışma.
  final String drill;
  final String previewUrl;

  /// Tarayıcıda ve Steam uygulamasında açılan Atölye sayfası.
  Uri get url => Uri.parse('https://steamcommunity.com/sharedfiles/filedetails/?id=$id');

  static const aimBotz = WorkshopMap(
    id: '3070244462',
    name: 'Aim Botz',
    focus: [TrainingCategory.reaction, TrainingCategory.correction, TrainingCategory.movement],
    summary: 'En yaygın ısınma haritası: sabit ve hareketli botlarla serbest aim çalışması.',
    drill: 'Sabit botlarda yalnızca ilk mermiyle kafa: 300 kill, ardından hareketli botlarda 200 kill.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/13267759808892368230/B93D15EA78C923D0ECC0D8357643C723D77986B8/',
  );

  static const fastAim = WorkshopMap(
    id: '3070758981',
    name: 'Fast Aim / Reflex Training',
    focus: [TrainingCategory.reaction],
    summary: 'Botlar bir aralıktan hızla geçer; tepki ve flick hızını zorlar.',
    drill: 'Her bota tek flick ve tek mermi: 3 x 2 dk. Iskada hızı değil isabeti koru.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/2504647575817453236/912361512EA66F5B6302A8BF83648D6D6AEA3100/',
  );

  static const trainingAim = WorkshopMap(
    id: '3356732599',
    name: 'training_aim_csgo2',
    focus: [TrainingCategory.correction, TrainingCategory.reaction],
    summary: 'Klasik aim haritasının CS2 portu: flick, tracking ve küçük hedef modları.',
    drill: 'Küçük hedeflerle micro-flick modu: hedefi geçmeden tek hareketle dur – 3 x 60 sn.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/2432599866532750803/555DF1BBD13FBCA21C63564491EC7E4812CE8A37/',
  );

  static const recoilMaster = WorkshopMap(
    id: '3100869952',
    name: 'Recoil Master',
    focus: [TrainingCategory.spray],
    summary: 'Silahların sprey paternini duvarda gösterir ve kontrolünü çalıştırır.',
    drill: 'AK-47 ve M4 ile ilk 10 mermiyi paterne oturt; sonra full sprey – 10 dk.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/12889963121978701241/98AD245A07CBA0E033F358DAE3647D7CA78AB750/',
  );

  static const yprac = WorkshopMap(
    id: '3070715607',
    name: 'Yprac Hub',
    focus: [TrainingCategory.crosshairPlacement],
    summary: 'Rekabetçi haritaların prefire rotaları ve utility çalışmaları.',
    drill: 'Oynadığın haritanın prefire rotasını nişanı kafa hizasında tutarak temizle – 15 dk.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/15407705735430208972/FF4B634F040E946D0353C8CEEFC07D8C6E957DCB/',
  );

  static const aimHub5e = WorkshopMap(
    id: '3086023598',
    name: '5E AimHub',
    focus: [TrainingCategory.crosshairPlacement, TrainingCategory.reaction],
    summary: 'Prefire ve aim modlarını tek haritada toplayan çalışma merkezi.',
    drill: 'Prefire modunda yaygın açıları, nişanı açının kenarında bekleterek tara – 10 dk.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/2483248314093438886/CF6040720A67FEB998AC83CC5A6E9EF6E05CEC09/',
  );

  static const csstats = WorkshopMap(
    id: '3070389038',
    name: 'CSStats Training Map',
    focus: [TrainingCategory.movement, TrainingCategory.crosshairPlacement],
    summary: 'Prefire, counter-strafe drilleri ve atış poligonu.',
    drill: 'Counter-strafe drili: A-D arasında tamamen dur, sonra tek atış – 10 dk.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/14656302576478546136/3A48BFA3D7BEC75EBEF8D848081F8223C8808756/',
  );

  static const movementHub = WorkshopMap(
    id: '3355497176',
    name: 'Movement Hub',
    focus: [TrainingCategory.movement],
    summary: 'Counter-strafe, bhop ve air-strafe çalışmaları.',
    drill: 'Counter-strafe bölümünde dur-ateş zamanlamasını çalış – 10 dk.',
    previewUrl:
        'https://images.steamusercontent.com/ugc/11566061435799873544/0ED5D8420DBCDB871909F5AA7222C08D6E50250F/',
  );

  static const catalog = [aimBotz, fastAim, trainingAim, recoilMaster, yprac, aimHub5e, csstats, movementHub];

  /// Bir alana uygun haritalar (katalog sırasıyla).
  static List<WorkshopMap> forCategory(TrainingCategory c) =>
      catalog.where((m) => m.focus.contains(c)).toList();

  /// Bir metinde (ör. plan maddesinin egzersizi) adı geçen harita.
  static WorkshopMap? findIn(String text) {
    final lower = text.toLowerCase();
    for (final m in catalog) {
      if (lower.contains(m.name.toLowerCase())) return m;
    }
    return null;
  }
}
