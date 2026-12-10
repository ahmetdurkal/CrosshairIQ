# CrosshairIQ

FACEIT entegrasyonlu CS2 nişan (aim) analizi uygulaması. Flutter + Dart, Riverpod, SQLite.

- **FACEIT Data API v4** ile nickname → player_id, genel istatistikler (ELO, K/D, HS%, Win Rate) ve son 30 maç (harita, skor, K/D/A, HS%) otomatik gelir.
- **Demo / video yükleme** (`.dem`, `.mp4`, `.mov`, `.mkv`, `.webm`, `.avi`): "Analiz ediliyor..." akışının ardından 4 maddelik aim raporu oluşur (Başlangıç Nişanı, Hedefe Giriş Süresi, Düzeltme, Atış Anı).
- **Çalışma planı**: analiz sonuçlarına göre önerilen egzersizler.

> **Analiz motoru şu an simülasyondur.** Dosya seçme, yükleme, ilerleme ve kayıt akışı gerçektir; metrikler dosyaya özgü sabit bir tohumla üretilir (`lib/services/demo_analyzer.dart`). Gerçek bir demo ayrıştırıcı/backend bağlandığında yalnızca `DemoAnalyzer.analyze` metodunun içi değişecek.

## Kurulum

```bash
./setup.sh                 # platform klasörleri, izinler, paketler
flutter run                # mobil cihaz / emülatör
flutter run -d chrome      # web önizleme (görsel ekleme mobil uygulamada)
flutter test               # birim + API + ekran testleri
```

### FACEIT API anahtarı

1. [developers.faceit.com](https://developers.faceit.com) → App Studio → uygulama oluştur → **API Keys** → *Server side* anahtar.
2. İki seçenek (anahtar koda yazılmaz):
   - Uygulama açılışında "FACEIT hesabını bağla" ekranına gir. Anahtar `flutter_secure_storage` ile cihazın güvenli deposuna kaydedilir (Keychain / Keystore).
   - Ya da derleme anında ver: `flutter run --dart-define=FACEIT_API_KEY=xxxx`. Bu durumda anahtar alanı gizlenir.
   - **Önerilen:** `.env.example` dosyasını `.env` olarak kopyala, anahtarı yaz ve
     `flutter run --dart-define-from-file=.env` ile çalıştır (`.vscode/launch.json` bunu otomatik yapar).
     `.env` `.gitignore`'dadır, repoya girmez.

## Klasör yapısı

```
lib/
├── main.dart / app.dart        # Başlatma, tema, AuthGate (profil + anahtar kontrolü)
├── models/                     # FaceitPlayer, FaceitMatch, FaceitMatchDetail, AnalysisResult,
│                               # FightAnalysis, TrainingItem, UserProfile, json_utils
├── services/
│   ├── faceit_api.dart         # Tüm HTTP çağrıları + Türkçe hata eşlemesi
│   ├── api_key_store.dart      # Güvenli anahtar deposu / --dart-define
│   ├── demo_analyzer.dart      # Analiz motoru (simülasyon)
│   ├── analysis_insights.dart  # Rapor maddelerinin açıklama metinleri
│   └── image_storage.dart      # Çatışma görselleri (mobil)
├── database/                   # SQLite şeması (v2) + repository'ler
├── providers/                  # Riverpod: faceit, user, analysis, fight, training, navigation
├── screens/
│   ├── auth/connect_screen.dart
│   ├── overview/               # Profil, 4 istatistik kartı, HS% trendi, son maçlar
│   ├── matches/                # FACEIT maç listesi + skor tablosu
│   ├── analysis/               # Yükleme, analiz raporu, çatışma detayı/düzenleme
│   └── training/
├── theme/ utils/ widgets/
```

## Notlar

- **Veritabanı v2:** Elle girilen maç tabloları kaldırıldı. Eski kurulumlarda `onUpgrade` eski maç/çatışma verisini siler, çalışma planını korur.
- **API istekleri:** `GET /players?nickname=`, `/players/{id}`, `/players/{id}/stats/cs2`, `/players/{id}/history?game=cs2&offset=0&limit=30`, `/matches/{id}/stats`. History yanıtında harita ve kişisel istatistik yok. Bunlar tek istekle `/players/{id}/games/cs2/stats` uç noktasından birleştirilir; o uç nokta yanıt vermezse ilk 12 maç için `/matches/{id}/stats` kullanılır.
- **Web:** FACEIT API'si CORS'a izin verdiği için web'de de çalışır.
