#!/usr/bin/env bash
# derle.sh <proje.zip> <çıktı klasörü>: projeyi Xcode ile imzasız derler. Çıktı: sonuc.zip (Payload/ + izinler.json)
set -euo pipefail
BURASI="$(cd "$(dirname "$0")" && pwd)"; CIKTI="$2"; mkdir -p "$CIKTI"; IS="$(cd "$CIKTI" && pwd)/is"; mkdir -p "$IS"
ditto -x -k "$1" "$IS" 2>/dev/null || unzip -qo "$1" -d "$IS"
# iOS'un zip'i üst klasörle gelir
[ -f "$IS/zipa.json" ] || { D=$(dirname "$(find "$IS" -maxdepth 2 -name zipa.json | head -1)"); mv "$D"/* "$IS"/; }
T="$IS/zipa.json"; al() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1])).get(sys.argv[2]) or "")' "$T" "$1"; }
KOK="$IS/kaynak/$(al kok)"; TUR="$(al tur)"; HEDEF="$(al hedef)"; CERCEVE="$(al cerceve)"; cd "$KOK"
find "$IS/kaynak" -name '*.sh' -exec chmod +x {} +
ZIPA_SURUM="$(al secilenSurum)"; [ -n "$ZIPA_SURUM" ] || ZIPA_SURUM="$(al surum)"; ZIPA_KIMLIK="$(al secilenKimlik)"; [ -n "$ZIPA_KIMLIK" ] || ZIPA_KIMLIK="$(al kimlik)"
export ZIPA_SURUM ZIPA_KIMLIK ZIPA_PROJE="$KOK"
# Projenin kendi hazırlık adımı: zipa-once.sh derlemeden önce, zipa-sonra.sh ($APP ile) derlemeden sonra çalışır
adim() { local F; F=$(find "$IS/kaynak" -maxdepth 4 -name "$1" -not -path '*/node_modules/*' | head -1); [ -n "$F" ] || return 0; echo "== $1"; (cd "$(dirname "$F")" && bash "./$1") || { echo "HATA: $1 yarıda kaldı"; exit 1; }; }
XC=$(ls -d /Applications/Xcode_*.app 2>/dev/null | grep -vi beta | sort -V | tail -1 || true); [ -z "$XC" ] || export DEVELOPER_DIR="$XC/Contents/Developer"
xcodebuild -version
asama() { echo "== $1 [$((SECONDS / 60)) dk $((SECONDS % 60)) sn]"; }
adim zipa-once.sh
xg() { curl -fsSL --retry 5 -o "$IS/xg.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
  echo "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  $IS/xg.zip" | shasum -a 256 -c - || { echo "HATA: XcodeGen dosyası beklenenden farklı"; exit 1; }
  unzip -qo "$IS/xg.zip" -d "$IS/xg"; "$IS/xg/xcodegen/bin/xcodegen" generate "$@"; }
if [ -n "$CERCEVE" ]; then . "$BURASI/turler.sh"; cevir; else case "$TUR" in
  XcodeGen) xg --spec "$(ls project.yml project.yaml 2>/dev/null | head -1)"; PROJE=$(ls -dt *.xcodeproj | head -1) ;;
  Xcode) PROJE=$(ls -d *.xcodeproj | grep -v '^Pods' | head -1) ;;
  *) python3 -I "$BURASI/topla.py" yalin "$T" > project.yml; xg; PROJE=$(ls -dt *.xcodeproj | head -1) ;;
esac; fi
NE=(-project "$PROJE")
if [ -f Podfile ]; then pod install; W=$(ls -d *.xcworkspace | head -1); [ -z "$W" ] || NE=(-workspace "$W"); fi
xcodebuild "${NE[@]}" -list -json > "$IS/liste.json"
SEMA=$(python3 -I "$BURASI/topla.py" sema "$IS/liste.json" "$HEDEF")
# "Güncelleme var" bildirimi: istenmişse uygulamaya bağlanır
EK=(); if [ "$(al guncelleme)" != kapali ]; then
  xcrun -sdk iphoneos clang -target arm64-apple-ios15.0 -fobjc-arc -fno-modules -Os -c "$BURASI/guncelleme.m" -o "$IS/guncelleme.o" && EK=("OTHER_LDFLAGS=\$(inherited) $IS/guncelleme.o -framework UIKit -framework Foundation")
fi
asama "Xcode derliyor"
xcodebuild "${NE[@]}" -scheme "$SEMA" -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$IS/dd" \
  -skipMacroValidation -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO ${EK[@]+"${EK[@]}"} build
asama "Paketleniyor"
APP=$(ls -d "$IS/dd/Build/Products/Release-iphoneos/"*.app | grep -v -- '-Runner.app' | head -1)
xcodebuild -project "$PROJE" -alltargets -configuration Release -sdk iphoneos -showBuildSettings -json > "$IS/ayar.json" 2>/dev/null || echo '[]' > "$IS/ayar.json"
export APP; adim zipa-sonra.sh
P="$CIKTI/paket"; mkdir -p "$P/Payload"; cp -RL "$APP" "$P/Payload/"; A="$P/Payload/$(basename "$APP")"
python3 -I "$BURASI/topla.py" izin "$T" "$IS/ayar.json" "$A" "$P/izinler.json" "$IS/yetki"
# Geçici imza, telefondaki asıl imzaya yer açar ve SideStore'un izinleri görmesini sağlar. İçteki parçalar önce.
find "$A" -depth \( -name '*.framework' -o -name '*.dylib' -o -name '*.appex' \) -print0 | while IFS= read -r -d '' X; do
  Y="$IS/yetki/$(basename "$X").plist"; if [ -f "$Y" ]; then codesign -f -s - --entitlements "$Y" "$X"; else codesign -f -s - "$X"; fi
done
Y="$IS/yetki/$(basename "$A").plist"; if [ -f "$Y" ]; then codesign -f -s - --entitlements "$Y" "$A"; else codesign -f -s - "$A"; fi
codesign --verify --deep --strict "$A"
(cd "$P" && zip -qr "$CIKTI/sonuc.zip" Payload izinler.json); ls -lh "$CIKTI/sonuc.zip"; asama "Bitti"
