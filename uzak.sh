#!/usr/bin/env bash
# uzak.sh <proje.zip>: Zipa kodun kendisini değil de kısa ömürlü bir GitHub adresini gönderdiyse projeyi oradan tamamlar.
# "kapi" işinde çalışır; indirilenden hiçbir şey çalıştırılmaz. Adres ve dosya adları günlüğe yazılmaz.
set -euo pipefail; export LANG=C.UTF-8 LC_ALL=C.UTF-8
W="$(mktemp -d)"; Z="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; mkdir "$W/a"; unzip -qo "$Z" -d "$W/a" 2>/dev/null || [ $? -le 1 ]
T="$(find "$W/a" -maxdepth 2 -name zipa.json | head -1)"; ADRES="$(python3 -I -c 'import json,sys;print((json.load(open(sys.argv[1])).get("uzak") or {}).get("adres",""))' "$T")"
[ -n "$ADRES" ] || exit 0
[[ "$ADRES" =~ ^https://codeload\.github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/ ]] || { echo "Beklenmeyen adres"; exit 1; }
printf 'url = "%s"\n' "${ADRES//\"/}" | curl -fsSL --proto =https --retry 3 --max-filesize 1900000000 -o "$W/r.zip" -K - 2>/dev/null || { echo "Kod indirilemedi"; exit 1; }
mkdir "$W/r" "$W/p"; unzip -qo "$W/r.zip" -d "$W/r"; rm "$W/r.zip"
python3 -I - "$T" "$W" <<'P'
import json, os, shutil, sys
t, w = sys.argv[1:]; d = json.load(open(t)); u = d.pop("uzak"); g = os.path.dirname(t)
ust = [x for x in os.listdir(f"{w}/r")]
if len(ust) != 1: sys.exit("Paket beklenenden farklı")
kaynak = f"{w}/p/kaynak"; os.makedirs(kaynak); kok = os.path.normpath(os.path.join(kaynak, u.get("klasor") or "."))
def ic(y):
    s = os.path.normpath(os.path.join(kok, y))
    # bağlar üzerinden dışarı yazılmasın
    if not s.startswith(kok + os.sep) or not os.path.realpath(os.path.dirname(s)).startswith(os.path.realpath(kaynak)): sys.exit("Yol klasörün dışına çıkıyor")
    return s
if kok != kaynak and not kok.startswith(kaynak + os.sep): sys.exit("Yol klasörün dışına çıkıyor")
if kok == kaynak: os.rmdir(kaynak)
shutil.move(f"{w}/r/{ust[0]}", kok)
for y in u.get("silinen") or []:
    s = ic(y)
    if os.path.lexists(s) and not os.path.isdir(s): os.remove(s)
for no, y in (u.get("ek") or {}).items():
    s = ic(y)
    if not no.isdigit(): sys.exit("Ek dosya adı geçersiz")
    os.makedirs(os.path.dirname(s), exist_ok=True)
    if os.path.lexists(s): os.remove(s)
    shutil.move(f"{g}/ek/{no}", s)
json.dump(d, open(f"{w}/p/zipa.json", "w"), ensure_ascii=False)
P
rm -f "$Z"; (cd "$W" && zip -qry1 "$Z" p); rm -rf "$W"
