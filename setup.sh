#!/usr/bin/env bash
# CrosshairIQ kurulum betiği.
# lib/ ve pubspec.yaml hazır; bu betik Android/iOS platform klasörlerini
# oluşturur ve image_picker için gereken izinleri ekler.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter bulunamadı. Kurulum: https://docs.flutter.dev/get-started/install"
  exit 1
fi

# Mevcut dosyaların (lib/, pubspec.yaml, test/) üzerine YAZMAZ; sadece eksikleri oluşturur.
flutter create --org com.crosshairiq --project-name crosshair_iq --platforms=android,ios .
flutter pub get

# --- iOS: galeri ve kamera izin açıklamaları ---
PLIST=ios/Runner/Info.plist
if [ -f "$PLIST" ]; then
  /usr/libexec/PlistBuddy -c "Add :NSPhotoLibraryUsageDescription string Aim analizi görselleri eklemek için galeriye erişim gerekiyor." "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :NSCameraUsageDescription string Aim analizi için fotoğraf çekmek amacıyla kamera erişimi gerekiyor." "$PLIST" 2>/dev/null || true
  echo "iOS izinleri eklendi."
fi

# --- Android: google_fonts'un release modda font indirebilmesi için INTERNET izni ---
MANIFEST=android/app/src/main/AndroidManifest.xml
if [ -f "$MANIFEST" ] && ! grep -q "android.permission.INTERNET" "$MANIFEST"; then
  perl -0pi -e 's|(<manifest[^>]*>)|$1\n    <uses-permission android:name="android.permission.INTERNET"/>|' "$MANIFEST"
  echo "Android INTERNET izni eklendi."
fi

echo
echo "Hazır! Çalıştırmak için:  flutter run"
