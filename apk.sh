#!/usr/bin/env bash
# apk.sh <proje.zip> <çıktı klasörü>: projeyi Linux'ta APK olarak derler. Çıktı: sonuc.zip (uygulama.apk + apk.json). Asıl imza telefonda atılır.
set -euo pipefail
# Bellek biterse GitHub'ın kendi programı değil derleme durur; yoksa makine kopar ve hata ancak 45 dakika sonra anlaşılır
echo 900 > /proc/self/oom_score_adj 2>/dev/null || true
BURASI="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$2"; CIKTI="$(cd "$2" && pwd)"; IS="$CIKTI/is"; mkdir -p "$IS/ham"
python3 -I "$BURASI/topla.py" ac "$1" "$IS/ham"; D=$(dirname "$(find "$IS/ham" -maxdepth 2 -name zipa.json | head -1)"); mv "$D/kaynak" "$D/zipa.json" "$IS/"; rm -rf "$IS/ham"
T="$IS/zipa.json"; al() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d.get(sys.argv[2]) or "")' "$T" "$1"; }; apk() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["apk"].get(sys.argv[2]) or "")' "$T" "$1"; }
asama() { echo "== $1 [$((SECONDS / 60)) dk $((SECONDS % 60)) sn]"; }
CERCEVE="$(al cerceve)"; YER="$(al kok)"; [ -z "$(al apkKok)" ] || { CERCEVE=android; YER="$(al apkKok)"; }; KOK="$IS/kaynak/$YER"; cd "$KOK"
find "$IS/kaynak" \( -name '*.sh' -o -name gradlew \) -not -path '*/node_modules/*' -exec chmod +x {} +
ZIPA_SURUM="$(apk surum)" ZIPA_KIMLIK="$(apk kimlik)" ZIPA_PROJE="$KOK" ZIPA_TARIF="$T" ZIPA_GUNCELLEME="$BURASI/android/guncelleme"; export ZIPA_SURUM ZIPA_KIMLIK ZIPA_PROJE ZIPA_TARIF ZIPA_GUNCELLEME
mkdir -p ~/.gradle/init.d; cp "$BURASI/android/zipa.gradle" ~/.gradle/init.d/
printf 'org.gradle.jvmargs=-Xmx4g -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8\nkotlin.daemon.jvmargs=-Xmx2g\norg.gradle.workers.max=4\norg.gradle.daemon=true\norg.gradle.parallel=true\norg.gradle.configuration-cache=false\norg.gradle.console=plain\n' >> ~/.gradle/gradle.properties
export ANDROID_HOME="${ANDROID_HOME:-/usr/local/lib/android/sdk}"; export ANDROID_SDK_ROOT="$ANDROID_HOME"
jdk() { local V="JAVA_HOME_$1_X64"; [ -n "${!V:-}" ] || return 1; export JAVA_HOME="${!V}" PATH="${!V}/bin:$PATH"; echo "== Java $1"; }
adim() { local F; F=$(find "$IS/kaynak" -maxdepth 4 -name "$1" -not -path '*/node_modules/*' | head -1); [ -n "$F" ] || return 0; echo "== $1"; (cd "$(dirname "$F")" && bash "./$1") || { echo "HATA: $1 yarıda kaldı"; exit 1; }; }
. "$BURASI/turler.sh"

# Gradle projesini derler. Bulunduğu klasörde settings.gradle olmalı.
gradle_derle() {
  local V G J J_MODUL GOREV; V=$(sed -n 's/^distributionUrl=.*gradle-\([0-9][0-9.]*\).*/\1/p' gradle/wrapper/gradle-wrapper.properties 2>/dev/null | head -1 || true)
  # Sarmalayıcı jar'ı depoda yoksa aynı sürüm için yeniden üretilir
  if [ ! -f gradlew ] || [ ! -f gradle/wrapper/gradle-wrapper.jar ]; then (mkdir -p "$IS/sar" && cd "$IS/sar" && touch settings.gradle && jdk 17 && gradle -q wrapper --gradle-version "${V:-8.14.3}"); mkdir -p gradle/wrapper; cp "$IS/sar/gradlew" .; cp "$IS/sar/gradle/wrapper/"* gradle/wrapper/; V="${V:-8.14.3}"; fi
  sed -i 's/\r$//' gradlew; chmod +x gradlew
  [ -z "$V" ] || [ "$(printf '%s\n7.3\n' "$V" | sort -V | head -1)" = 7.3 ] || J=11; J="${J:-${1:-17}}"
  rm -f local.properties; echo "sdk.dir=$ANDROID_HOME" > local.properties
  jdk "$J"; asama "Gradle ${V:-?} derliyor"
  J_MODUL="$(al apkModul)"; [ -n "$J_MODUL" ] || J_MODUL=app; [ "$J_MODUL" = . ] && GOREV=assembleRelease || GOREV=":${J_MODUL//\//:}:assembleRelease"
  G=(./gradlew "$GOREV" --stacktrace -PreactNativeArchitectures=arm64-v8a,armeabi-v7a)
  "${G[@]}" 2>&1 | tee "$IS/gradle.txt" && return 0
  # Bazı projeler daha yeni Java ister, bunu ancak derlerken söyler
  if [ "$J" != 21 ] && grep -qE 'release: 21|source release: 21|Java 21|JVM 21|version 21|class file version 65' "$IS/gradle.txt"; then jdk 21; ./gradlew --stop >/dev/null || true; "${G[@]}"; else return 1; fi
}
# Hazır Android klasörü yoksa üretilene Zipa'daki simge konur
simge_android() { local S H; S="$(al simgeDosyasi)"; [ -n "$S" ] && [ -f "$KOKU/$S" ] || return 0; rm -rf "$1"/mipmap-anydpi-v26 "$1"/mipmap-*/ic_launcher*; H="$1/mipmap-xxxhdpi"; mkdir -p "$H"; for A in ic_launcher ic_launcher_round; do cp "$KOKU/$S" "$H/$A.png"; done; }

KOKU="$PWD" PM=npm; export NODE_BINARY; NODE_BINARY=$(command -v node || true)
adim zipa-android-once.sh
touch "$IS/basladi"
case "$CERCEVE" in
  android) gradle_derle ;;
  capacitor)
    capacitor_hazirla android
    if [ ! -d android ]; then npx cap add android; simge_android android/app/src/main/res; fi
    npx cap sync android; cd android; gradle_derle 21 ;;
  expo)
    paketler
    if [ ! -d android ]; then
      [ ! -f app.json ] || node -e 'const f=require("fs"),a=JSON.parse(f.readFileSync("app.json"));const e=a.expo??a;e.android={...e.android,package:process.env.ZIPA_KIMLIK};f.writeFileSync("app.json",JSON.stringify(a,null,2))'
      npx expo prebuild --platform android --no-install; fi
    cd android; gradle_derle ;;
  react-native) [ -d android ] || dur "React Native projesinde android klasörü yok"; paketler; cd android; gradle_derle ;;
  flutter)
    flutter_al; jdk 17
    if [ ! -d android ]; then AD=$(sed -n 's/^name: *\([a-z0-9_]*\).*/\1/p' pubspec.yaml | head -1); flutter create --platforms=android --project-name "${AD:-uygulama}" .; simge_android android/app/src/main/res; fi
    flutter pub get; asama "Flutter derliyor"; flutter build apk --release --target-platform android-arm,android-arm64 --build-name "$ZIPA_SURUM" --build-number "$(apk kod)" ;;
  godot)
    jdk 17; godot_al templates/android_source.zip templates/android_release.apk templates/android_debug.apk
    M="${SURUM%-stable}"; M="$(echo "$M" | cut -d. -f1,2)"; mkdir -p ~/.config/godot
    printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/java_sdk_path = "%s"\nexport/android/android_sdk_path = "%s"\n' "$JAVA_HOME" "$ANDROID_HOME" | tee ~/.config/godot/editor_settings-4.tres > ~/.config/godot/"editor_settings-$M.tres"
    AYAR=$(python3 -I "$BURASI/topla.py" godot-android "$T" "$PWD"); mkdir -p "$IS/godotapk"
    # Telefonların okuduğu resim biçimi kapalıysa Android'e çıkarılamaz
    grep -q 'import_etc2_astc=true' project.godot || { grep -q '^\[rendering\]' project.godot && sed -i 's/^\[rendering\]$/[rendering]\n\ntextures\/vram_compression\/import_etc2_astc=true/' project.godot || printf '\n[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n' >> project.godot; }
    godot_ithal; asama "Godot derliyor"
    "$GODOT" --headless --install-android-build-template --export-release "$AYAR" "$IS/godotapk/oyun.apk" > "$IS/cikar.txt" 2>&1 || true
    [ -f "$IS/godotapk/oyun.apk" ] || { grep -vE '^\s*$' "$IS/cikar.txt" | tail -120; dur "Godot APK'yı çıkaramadı"; } ;;
  web)
    K="$IS/kabuk"; cp -R "$BURASI/android/kabuk" "$K"; web_kopyala "$K/app/src/main/assets/web"; mkdir -p "$K/app/src/main/res/values"
    printf '<resources><style name="Kabuk" parent="@android:style/Theme.DeviceDefault.DayNight"><item name="android:windowNoTitle">true</item><item name="android:windowActionBar">false</item></style></resources>' > "$K/app/src/main/res/values/tema.xml"
    simge_android "$K/app/src/main/res"; python3 -I "$BURASI/topla.py" kabuk-android "$T" "$K"; cd "$K"; gradle_derle ;;
  *) dur "Bu projeden APK çıkarılamıyor" ;;
esac
asama "Paketleniyor"
# Bölünmüş çıktılarda önce hepsini içeren, yoksa 64 bit telefon için olan seçilir
APK=$(find "$IS" -name '*.apk' -newer "$IS/basladi" \( -path '*/outputs/*' -o -path '*/godotapk/*' \) -not -path '*/androidTest/*' -not -name '*-debug*' | python3 -I -c 'import os,sys
l=[x.strip() for x in sys.stdin if x.strip()]
print(min(l,key=lambda x:("universal" not in x, "/flutter-apk/" not in x and any("/flutter-apk/" in y for y in l), "/app/build/" not in x, "arm64" not in x and any("arm64" in y for y in l), -os.path.getsize(x))) if l else "")')
[ -n "$APK" ] || dur "Derleme bitti ama APK bulunamadı"
BT=$(ls -d "$ANDROID_HOME"/build-tools/*/ | grep -E '/[0-9.]+/$' | sort -V | tail -1); cp "$APK" "$IS/ham.apk"; zip -qd "$IS/ham.apk" 'META-INF/MANIFEST.MF' 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' >/dev/null 2>&1 || true
"$BT/zipalign" -f -P 16 4 "$IS/ham.apk" "$IS/uygulama.apk"; "$BT/zipalign" -c -P 16 4 "$IS/uygulama.apk" || dur "APK hizalanamadı"
APK="$IS/uygulama.apk"; export APK; adim zipa-android-sonra.sh
"$BT/aapt2" dump badging "$IS/uygulama.apk" > "$IS/rozet.txt"; head -12 "$IS/rozet.txt"
python3 -I - "$IS/rozet.txt" "$T" "$IS/apk.json" <<'P'
import json, re, sys
m = open(sys.argv[1], encoding="utf-8").read(); a = json.load(open(sys.argv[2]))["apk"]
p = re.search(r"package: name='([^']*)' versionCode='(\d+)' versionName='([^']*)'", m); s = re.search(r"(?m)^(?:sdkVersion|minSdkVersion):'(\d+)'", m); n = re.search(r"native-code: (.*)", m); l = re.search(r"application-label:'(.*)'", m)
b = {"kimlik": p[1], "kod": int(p[2]), "surum": p[3], "ad": l[1] if l else "", "enAz": int(s[1]) if s else 1, "islemci": re.findall(r"'([^']+)'", n[1]) if n else []}
if b["kimlik"] != a["kimlik"] or b["kod"] != a["kod"]: sys.exit(f"HATA: Derlenen uygulamanın kimliği {b['kimlik']} ({b['kod']}), beklenen {a['kimlik']} ({a['kod']})")
json.dump(b, open(sys.argv[3], "w"), ensure_ascii=False); print(b)
P
(cd "$IS" && zip -q0 "$CIKTI/sonuc.zip" uygulama.apk apk.json); ls -lh "$CIKTI/sonuc.zip"; asama "Bitti"
