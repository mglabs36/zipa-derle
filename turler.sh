# derle.sh (iPhone) ve apk.sh (Android) içinden okunur: Flutter, React Native, Expo, Capacitor, Godot ve web projelerini hazırlar.
# cevir: projeyi Xcode projesine çevirir.
# Bitince çalışma klasörü .xcodeproj'un yanıdır; PROJE ve HEDEF ayarlanmıştır.
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 CI=1 EXPO_NO_TELEMETRY=1 EXPO_NO_GIT_STATUS=1 NEXT_TELEMETRY_DISABLED=1 FLUTTER_SUPPRESS_ANALYTICS=true COCOAPODS_DISABLE_STATS=1 npm_config_audit=false npm_config_fund=false COREPACK_ENABLE_DOWNLOAD_PROMPT=0
dur() { echo "HATA: $1"; exit 1; }
var_mi() { node -e 'const p=JSON.parse(require("fs").readFileSync("package.json"));const y=process.argv[1].split(".");process.exit((y[0]=="scripts"?p.scripts?.[y[1]]:{...p.dependencies,...p.devDependencies}[process.argv[1]])?0:1)' "$1" 2>/dev/null; }

# Kilit dosyası hangi araca aitse paketleri o kurar. Tek depoda birden çok proje varsa kilit üst klasörde olabilir.
paketler() {
  [ -f package.json ] || return 0
  local K="$PWD"; while [ "$K" != "$IS/kaynak" ] && [ "$K" != / ] && ! ls "$K"/{package-lock.json,yarn.lock,pnpm-lock.yaml,bun.lock,bun.lockb} >/dev/null 2>&1; do K=$(dirname "$K"); done
  [ "$K" != / ] || K="$PWD"; ls "$K"/{package-lock.json,yarn.lock,pnpm-lock.yaml,bun.lock,bun.lockb} >/dev/null 2>&1 || K="$PWD"
  echo "== Paketler kuruluyor"
  if [ -f "$K/pnpm-lock.yaml" ]; then command -v pnpm >/dev/null || npm i -g pnpm; (cd "$K" && { pnpm install --frozen-lockfile || pnpm install --no-frozen-lockfile; }); PM=pnpm
  elif [ -f "$K/yarn.lock" ]; then
    if grep -q '"packageManager"' "$K/package.json" 2>/dev/null; then npm i -g --force corepack; corepack enable; else command -v yarn >/dev/null || npm i -g yarn; fi
    (cd "$K" && { YARN_ENABLE_IMMUTABLE_INSTALLS=false yarn install; }); PM=yarn
  elif [ -f "$K/bun.lock" ] || [ -f "$K/bun.lockb" ]; then command -v bun >/dev/null || npm i -g bun; (cd "$K" && bun install); PM="bun run"
  else (cd "$K" && { { [ -f package-lock.json ] && npm ci; } || npm install || npm install --legacy-peer-deps; }); PM=npm; fi
}
web_derle() { var_mi scripts.build || return 0; echo "== Web kısmı derleniyor"; case "${PM:-npm}" in npm) CI=false npm run build ;; pnpm) CI=false pnpm run build ;; yarn) CI=false yarn build ;; *) CI=false bun run build ;; esac; }

# Uygulama simgesini hazır gelen simge kümesine koyar
simge_koy() {
  local S="$1" H="$2"; [ -n "$S" ] && [ -f "$S" ] || return 0; mkdir -p "$H"
  sips -s format png -z 1024 1024 "$S" --out "$H/zipa-simge.png" >/dev/null || return 0
  printf '{"images":[{"filename":"zipa-simge.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"zipa","version":1}}' > "$H/Contents.json"
}
xcodeproj_bul() {
  local P; P=$(find "$1" -maxdepth 3 -name '*.xcodeproj' -not -name 'Pods.xcodeproj' -not -path '*/Pods/*' -not -path '*/node_modules/*' | awk '{print length, $0}' | sort -n | head -1 | cut -d' ' -f2-)
  [ -n "$P" ] || dur "iOS projesi oluşturulamadı"
  cd "$(dirname "$P")"; PROJE=$(basename "$P"); [ -n "$HEDEF" ] && [ "$HEDEF" != "$CERCEVE" ] || HEDEF="${PROJE%.xcodeproj}"
}

# Aracı indirir ve özgün özetiyle denetler: arac_al <ad> <adres> <özet> <256|512>
ARAC="$IS/arac"
arac_al() { mkdir -p "$ARAC"; curl -fsSL --retry 5 -o "$ARAC/$1" "$2"; echo "$3  $ARAC/$1" | shasum -a "$4" -c - >/dev/null || dur "$1 beklenenden farklı indi"; asama "$1 indirildi"; }

flutter_al() {
  command -v flutter >/dev/null && return 0
  local M IST SIS=macos; [ "$(uname)" = Darwin ] || SIS=linux; M=$([ "$(uname -m)" = arm64 ] && echo arm64 || echo x64); IST=$(python3 -I -c 'import json;print(json.load(open(".fvmrc")).get("flutter") or "")' 2>/dev/null || true)
  curl -fsSL --retry 5 -o "$IS/fl.json" https://storage.googleapis.com/flutter_infra_release/releases/releases_$SIS.json
  # İstenen sürüm yoksa bu işlemciyi destekleyen en yeni kararlı sürüm
  read -r YOL OZET SURUM < <(python3 -I - "$IS/fl.json" "$M" "$IST" <<'P'
import json, sys
l = [r for r in json.load(open(sys.argv[1]))["releases"] if r["channel"] == "stable" and r.get("dart_sdk_arch", "x64") == sys.argv[2]]
if not l: sys.exit("HATA: Bu makine için Flutter bulunamadı")
r = next((x for x in l if x["version"].lstrip("v") == sys.argv[3]), max(l, key=lambda x: x["release_date"])); print(r["archive"], r["sha256"], r["version"])
P
)
  local F; F="$(basename "$YOL")"; echo "== Flutter $SURUM"; arac_al "$F" "https://storage.googleapis.com/flutter_infra_release/releases/$YOL" "$OZET" 256
  mkdir -p "$IS/flsdk"; case "$F" in *.zip) unzip -qo "$ARAC/$F" -d "$IS/flsdk" ;; *) tar -xf "$ARAC/$F" -C "$IS/flsdk" ;; esac; rm -f "$ARAC/$F"; asama "Flutter açıldı"; export PATH="$IS/flsdk/flutter/bin:$PATH"
}

# Projenin istediği Godot sürümü ve verilen şablonları: godot_al <şablon dosyası>... İndirilenler Godot'un kendi özet listesiyle denetlenir.
godot_al() {
  local AILE M U DOSYA SIS D="$IS/godot"; mkdir -p "$D"
  AILE=$(sed -n 's/^config\/features=.*"\(4\.[0-9][0-9]*\)".*/\1/p' project.godot | head -1); [ -n "$AILE" ] || dur "Projede Godot sürümü yazmıyor"
  # Projenin kendi derleme dosyasında kesin sürüm yazıyorsa o, yoksa o ailenin en yeni kararlı sürümü
  SURUM=$(grep -rhoE "\b${AILE//./\\.}(\.[0-9]+)?-stable\b" .github/workflows 2>/dev/null | sort -V | tail -1 || true)
  [ -n "$SURUM" ] || SURUM=$(git ls-remote --tags https://github.com/godotengine/godot "$AILE-stable" "$AILE.*-stable" | sed 's#.*refs/tags/##' | grep -E '^[0-9.]+-stable$' | sort -V | tail -1); [ -n "$SURUM" ] || dur "Godot $AILE bulunamadı"
  U="https://github.com/godotengine/godot/releases/download/$SURUM"; M=$([ "$(uname -m)" = arm64 ] && echo arm64 || echo x86_64); SIS="macos\.($M|universal)"; [ "$(uname)" = Darwin ] || SIS="linux\.$M"
  curl -fsSL --retry 5 -o "$D/ozet" "$U/SHA512-SUMS.txt"; DOSYA=$(awk '{print $2}' "$D/ozet" | grep -E "^Godot_v${SURUM}_${SIS}\.zip$" | head -1); [ -n "$DOSYA" ] || dur "Bu makine için Godot $SURUM yok"
  local F S="Godot_v${SURUM}_export_templates.tpz"; echo "== Godot $SURUM"
  for F in "$DOSYA" "$S"; do arac_al "$F" "$U/$F" "$(awk -v f="$F" '$2==f{print $1}' "$D/ozet")" 512; done
  unzip -qo "$ARAC/$DOSYA" -d "$D"; local T
  if [ "$(uname)" = Darwin ]; then GODOT=$(ls "$D"/*.app/Contents/MacOS/Godot | head -1); T="$HOME/Library/Application Support/Godot"; else GODOT=$(ls "$D"/Godot_v*linux* | head -1); chmod +x "$GODOT"; T="$HOME/.local/share/godot"; fi
  T="$T/export_templates/${SURUM/-/.}"; mkdir -p "$T"; unzip -qoj "$ARAC/$S" templates/version.txt "$@" -d "$T"; rm -f "$ARAC/$S"
}
godot_ithal() { asama "Oyunun dosyaları hazırlanıyor"; "$GODOT" --headless --import > "$IS/ithal.txt" 2>&1 || { tail -60 "$IS/ithal.txt"; dur "Godot projeyi açamadı"; }; }

# Capacitor'ın eksik paketlerini ve web kısmını hazırlar: capacitor_hazirla <ios|android>
capacitor_hazirla() {
  paketler; [ -f package.json ] || npm init -y >/dev/null
  local B EK=() X W; B=$(node -p 'try{require(process.cwd()+"/node_modules/@capacitor/core/package.json").version}catch{""}'); for X in core cli "$1"; do [ -d "node_modules/@capacitor/$X" ] || EK+=("@capacitor/$X${B:+@^$B}"); done; [ -z "${EK[*]-}" ] || npm install --no-save --legacy-peer-deps "${EK[@]}"
  web_derle
  W=$(npx cap config --json 2>/dev/null | python3 -I -c 'import json,sys;print(json.load(sys.stdin)["app"]["webDir"])' 2>/dev/null || echo www); [ -f "$W/index.html" ] || dur "Web klasöründe ($W) index.html yok"
}
# Web projesini derleyip verilen klasöre kopyalar
web_kopyala() {
  local W= X; paketler; web_derle
  if var_mi scripts.build; then for X in dist build out www .output/public public; do [ -f "$X/index.html" ] && { W="$X"; break; }; done; [ -n "$W" ] || W=$(find dist build -maxdepth 3 -name index.html 2>/dev/null | head -1 | xargs -I{} dirname {} || true); fi
  [ -n "$W" ] || { [ -f index.html ] && W=. ; } || dur "Derlenen web klasöründe index.html bulunamadı"
  echo "== Web klasörü: $W"; mkdir -p "$1"
  (cd "$W" && tar -cf - --exclude './node_modules' --exclude './.git' --exclude './.github' --exclude './zipa-once.sh' --exclude './zipa-sonra.sh' .) | tar -xf - -C "$1"
}

cevir() {
  local KOKU="$PWD" SIMGE; SIMGE="$(al simgeDosyasi)"; [ -z "$SIMGE" ] || SIMGE="$KOKU/$SIMGE"; PM=npm; export NODE_BINARY; NODE_BINARY=$(command -v node || true)
  case "$CERCEVE" in
    flutter)
      flutter_al
      if [ ! -d ios ]; then AD=$(sed -n 's/^name: *\([a-z0-9_]*\).*/\1/p' pubspec.yaml | head -1); flutter create --platforms=ios --project-name "${AD:-uygulama}" .; simge_koy "$SIMGE" ios/Runner/Assets.xcassets/AppIcon.appiconset; fi
      # Derleme Xcode'da yapılır, burada yalnızca ayarlar üretilir
      flutter pub get; flutter build ios --release --no-codesign --config-only; xcodeproj_bul ios ;;
    capacitor)
      capacitor_hazirla ios
      if [ ! -d ios ]; then npx cap add ios; simge_koy "$SIMGE" ios/App/App/Assets.xcassets/AppIcon.appiconset; fi
      npx cap sync ios; xcodeproj_bul ios ;;
    expo)
      paketler
      if [ ! -d ios ]; then
        [ ! -f app.json ] || node -e 'const f=require("fs"),a=JSON.parse(f.readFileSync("app.json"));const e=a.expo??a;e.ios={...e.ios,bundleIdentifier:e.ios?.bundleIdentifier||process.env.ZIPA_KIMLIK};f.writeFileSync("app.json",JSON.stringify(a,null,2))'
        npx expo prebuild --platform ios --no-install; fi
      xcodeproj_bul ios ;;
    godot)
      local AYAR X="$IS/godotxc"; godot_al templates/ios.zip; AYAR=$(python3 -I "$BURASI/topla.py" godot "$T" "$PWD"); mkdir -p "$X"
      godot_ithal
      asama "Xcode projesi üretiliyor"; "$GODOT" --headless --export-release "$AYAR" "$X/Oyun.xcodeproj" > "$IS/cikar.txt" 2>&1 || true
      grep -E 'ERROR|SCRIPT ERROR|Parse Error|WARNING' "$IS/cikar.txt" | sort | uniq -c | sort -rn | head -40 || true
      [ -d "$X/Oyun.xcodeproj" ] || { tail -60 "$IS/cikar.txt"; dur "Godot, Xcode projesini üretemedi"; }
      cd "$X"; PROJE=Oyun.xcodeproj; HEDEF=Oyun ;;
    react-native) paketler; xcodeproj_bul ios ;;
    web)
      K="$IS/kabuk"; web_kopyala "$K/web"
      cp "$BURASI/kabuk/Uygulama.swift" "$K/"; mkdir -p "$K/Assets.xcassets"; echo '{"info":{"author":"zipa","version":1}}' > "$K/Assets.xcassets/Contents.json"; simge_koy "$SIMGE" "$K/Assets.xcassets/AppIcon.appiconset"
      python3 -I "$BURASI/topla.py" kabuk "$T" "$K/web" > "$K/project.yml"; cd "$K"; xg; HEDEF=Uygulama; xcodeproj_bul . ;;
    *) dur "Bilinmeyen proje türü: $CERCEVE" ;;
  esac
}
