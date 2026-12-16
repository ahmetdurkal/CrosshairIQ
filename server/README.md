# CrosshairIQ analiz sunucusu (Faz 1)

CS2 video kaydından **gerçek** aim metrikleri çıkarır. Yapay zekâ kullanmaz.

| Metrik | Nasıl ölçülür |
|---|---|
| Atış anları | Sesteki ani yükselmeler. Başka oyuncuların atışları, ses yüksekliği ve namlu parlaması şartıyla elenir |
| Flick / başlangıç nişanı | Nişangah hep ekranın ortasında, fareyi çevirmek sahneyi kaydırır. Ardışık karelerin kayması faz korelasyonuyla ölçülür |
| Overflick / düzeltme | Flick'ten sonra nişanın hedefi geçip geri dönmesi ya da kısa kalıp mikro düzeltme yapması |
| Atışta nişan hareketi | Atış anındaki dönüş hızı |
| Kill | Sağ üstteki kill feed'de kırmızı çerçeveli yeni satır |

Uzaklıklar **1920×1080 referans ekranda piksel** olarak döner (ekran ortasında 1° ≈ 12,6 px).
Video hangi çözünürlükte olursa olsun sonuçlar karşılaştırılabilir.

## Çalıştırma

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
.venv/bin/uvicorn crosshairiq.app:app --port 8000
```

Uygulama varsayılan olarak `http://localhost:8000` adresine bağlanır. Başka bir adres için:

```bash
flutter run --dart-define=ANALYSIS_SERVER_URL=http://192.168.1.20:8000
```

Android emülatöründen bilgisayardaki sunucuya `http://10.0.2.2:8000` ile erişilir.

Testler: `.venv/bin/python -m pytest`

## API

`POST /analyze`: multipart, alan adı `file` (.mp4 .mov .mkv .webm .avi). Video geçici
olarak yazılır, analiz edilir ve hemen silinir.

Ortam değişkenleri: `CIQ_MAX_UPLOAD_MB` (varsayılan 1024), `CIQ_CORS_ORIGINS` (varsayılan `*`).

## Bilinen sınırlar

- **Sesi olmayan videolarda** atış bulunamaz.
- **Yakın bir duvar ekranı kaplarken yana yürümek** (ör. kapı arkasından peek), tek kamera
  görüntüsünde nişan dönüşünden ayırt edilemeyebilir. Böyle çatışmalar `reliable: false`
  olarak işaretlenir.
- Kill cam, tekrar ve ağır çekim içeren montajlar ölçümleri bozabilir. Logo ve siyah ekranlar
  otomatik atlanır.
- 4:3 stretched çözünürlüklerde yatay değerler gerçeğinden büyük çıkar.
- Seri içindeki mermi sayısı yankılar yüzünden ±1 sapabilir.
- Faz 2'de (düşman tespiti) hedefin gerçek konumu da ölçülecek. Şimdilik "başlangıç nişanı",
  atış anındaki nişan konumuna göredir.

## Dağıtım notu

Cloud Run'ın tek istek boyutu sınırı 32 MB. Büyük videolar için istemcinin dosyayı önce
imzalı bir URL ile bulut depolamaya yüklemesi gerekir. Bu adım henüz yok, şimdilik yerel
ya da kendi sunucunda çalıştır.
