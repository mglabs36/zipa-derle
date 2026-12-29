"""Derlemenin Xcode dışındaki küçük işleri: şema seçme, ad ve Bundle ID değiştirme, izinleri toplama."""
import json, os, plistlib, re, sys
from pathlib import Path


def ac(v, ayar):
    """$(AD) değişkenlerini yerine koyar. Takım öneki telefonda, imza sırasında belli olur."""
    if isinstance(v, str):
        return re.sub(r"\$[({]([A-Za-z0-9_]+)[^)}]*[)}]", lambda m: m[0] if m[1].endswith("IdentifierPrefix") or m[1] == "DEVELOPMENT_TEAM" else ayar.get(m[1], ""), v)
    if isinstance(v, list):
        return [ac(x, ayar) for x in v]
    if isinstance(v, dict):
        return {k: ac(x, ayar) for k, x in v.items()}
    return v


def sema(liste, hedef):
    d = json.load(open(liste)); s = (d.get("project") or d.get("workspace") or {}).get("schemes") or []
    if hedef in s:
        return hedef
    if not s:
        sys.exit("HATA: Projede derlenecek şema bulunamadı.")
    return next((x for x in s if x.lower().startswith(hedef.lower())), s[0])


def yalin(tarif):
    """Proje dosyası olmayan kaynak klasörü için project.yml"""
    t = json.load(open(tarif)); ad = re.sub(r"\W", "", t.get("hedef") or "") or "Uygulama"
    a = {"PRODUCT_BUNDLE_IDENTIFIER": t.get("kimlik") or "com.zipa.uygulama", "SWIFT_VERSION": "5.0", "MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "1", "TARGETED_DEVICE_FAMILY": "1",
         "INFOPLIST_KEY_UILaunchScreen_Generation": "YES", "GENERATE_INFOPLIST_FILE": "YES", "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait"}
    if t.get("kopru"):
        a["SWIFT_OBJC_BRIDGING_HEADER"] = t["kopru"]
    return json.dumps({"name": ad, "options": {"deploymentTarget": {"iOS": "17.0"}}, "targets": {ad: {"type": "application", "platform": "iOS", "sources": [{"path": ".", "excludes": ["project.yml", "*.xcodeproj"]}], "settings": {"base": a}}}}, ensure_ascii=False)


def kabuk(tarif, web):
    """Düz web projesinin iOS kabuğu için project.yml"""
    t = json.load(open(tarif)); kod, yon = "", ""
    for p in Path(web).rglob("*"):
        if p.suffix in (".js", ".mjs", ".html") and p.is_file() and p.stat().st_size < 20 << 20:
            kod += p.read_text("utf-8", "ignore")
        if p.suffix == ".webmanifest" or p.name == "manifest.json":
            try: yon = yon or str(json.load(open(p)).get("orientation") or "")
            except (ValueError, AttributeError): pass
    dik, yatay = ["UIInterfaceOrientationPortrait"], ["UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
    b = {"UILaunchScreen": {}, "CFBundleShortVersionString": "$(MARKETING_VERSION)", "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)", "CFBundleDisplayName": t.get("ad") or "Uygulama",
         "UISupportedInterfaceOrientations": dik if yon.startswith("portrait") else yatay if yon.startswith("landscape") else dik + yatay}
    # Bu yazılar olmadan iOS izin istemeden uygulamayı kapatır
    for ara, k, m in [("getUserMedia", "NSCameraUsageDescription", "Uygulama kamerayı kullanmak istiyor."), ("getUserMedia", "NSMicrophoneUsageDescription", "Uygulama mikrofonu kullanmak istiyor."),
                      ('type="file"', "NSCameraUsageDescription", "Fotoğraf çekip eklemek için."), ("geolocation", "NSLocationWhenInUseUsageDescription", "Uygulama konumunu kullanmak istiyor."), ("DeviceMotion", "NSMotionUsageDescription", "Uygulama telefonun hareketini kullanmak istiyor.")]:
        if ara in kod: b.setdefault(k, m)
    a = {"PRODUCT_BUNDLE_IDENTIFIER": t.get("kimlik") or "com.zipa.uygulama", "SWIFT_VERSION": "5.0", "MARKETING_VERSION": t.get("surum") or "1.0", "CURRENT_PROJECT_VERSION": "1", "TARGETED_DEVICE_FAMILY": "1,2", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon" if (Path(web).parent / "Assets.xcassets/AppIcon.appiconset").is_dir() else ""}
    return json.dumps({"name": "Uygulama", "options": {"deploymentTarget": {"iOS": "16.0"}}, "targets": {"Uygulama": {"type": "application", "platform": "iOS", "sources": ["Uygulama.swift", "Assets.xcassets", {"path": "web", "type": "folder", "buildPhase": "resources"}],
        "info": {"path": "Info.plist", "properties": b}, "settings": {"base": a}}}}, ensure_ascii=False)


def ac_zip(zip_, klasor):
    """Zip'i Linux'ta doğru adlarla açar: iOS adları UTF-8 yazar ama işaretini koymaz. Bağlar yalnızca klasörün içini gösterebilir."""
    import os, stat, zipfile
    kok = Path(klasor).resolve(); baglar = []
    with zipfile.ZipFile(zip_) as z:
        for i in z.infolist():
            ad = i.filename
            if not i.flag_bits & 0x800:
                try: ad = ad.encode("cp437").decode("utf-8")
                except UnicodeError: pass
            h = kok / ad
            if ".." in Path(ad).parts or not str(h).startswith(str(kok)): sys.exit("HATA: Zip'te geçersiz yol var")
            mod = i.external_attr >> 16
            if ad.endswith("/"): h.mkdir(parents=True, exist_ok=True); continue
            h.parent.mkdir(parents=True, exist_ok=True)
            if stat.S_ISLNK(mod): baglar.append((h, z.read(i).decode("utf-8", "replace"))); continue
            with z.open(i) as g, open(h, "wb") as c:
                while v := g.read(1 << 20): c.write(v)
            if mod & 0o111: os.chmod(h, 0o755)
    for h, y in baglar:
        if not os.path.isabs(y) and os.path.normpath(h.parent / y).startswith(str(kok)) and not h.exists(): h.symlink_to(y)


def kabuk_android(tarif, klasor):
    """Düz web projesinin Android kabuğundaki AndroidManifest.xml"""
    t = json.load(open(tarif)); a = t["apk"]; kod, yon = "", ""; web = Path(klasor) / "app/src/main/assets/web"
    for p in web.rglob("*"):
        if p.suffix in (".js", ".mjs", ".html") and p.is_file() and p.stat().st_size < 20 << 20: kod += p.read_text("utf-8", "ignore")
        if p.suffix == ".webmanifest" or p.name == "manifest.json":
            try: yon = yon or str(json.load(open(p)).get("orientation") or "")
            except (ValueError, AttributeError): pass
    izin = ["INTERNET"] + ["CAMERA", "RECORD_AUDIO", "MODIFY_AUDIO_SETTINGS"] * ("getUserMedia" in kod) + ["ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION"] * ("geolocation" in kod) + ["VIBRATE"] * (".vibrate" in kod)
    simge = "@mipmap/ic_launcher" if (Path(klasor) / "app/src/main/res/mipmap-xxxhdpi/ic_launcher.png").is_file() else "@android:drawable/sym_def_app_icon"
    y = "portrait" if yon.startswith("portrait") else "sensorLandscape" if yon.startswith("landscape") else "unspecified"
    m = "".join(f'<uses-permission android:name="android.permission.{x}"/>' for x in izin) + ('<uses-feature android:name="android.hardware.camera" android:required="false"/>' if "CAMERA" in izin else "")
    (Path(klasor) / "app/src/main/AndroidManifest.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">{m}
<application android:label="Uygulama" android:icon="{simge}" android:hardwareAccelerated="true" android:theme="@android:style/Theme.DeviceDefault.DayNight" android:allowBackup="true">
<activity android:name=".AnaEkran" android:exported="true" android:launchMode="singleTask" android:screenOrientation="{y}" android:theme="@style/Kabuk" android:windowSoftInputMode="adjustResize" android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|keyboard|keyboardHidden|navigation|uiMode|density">
<intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity></application></manifest>
""", "utf-8")


def godot_android(tarif, klasor):
    """Godot'un Android ayarını hazırlar, yoksa ekler. Yazdığı: ayarın adı."""
    a = json.load(open(tarif))["apk"]
    return preset(klasor, "Android", {"gradle_build/use_gradle_build": "true", "gradle_build/export_format": "0", "package/unique_name": json.dumps(a["kimlik"]), "package/name": json.dumps(a["ad"], ensure_ascii=False),
        "package/signed": "false", "version/code": str(a["kod"]), "version/name": json.dumps(a["surum"]), "architectures/arm64-v8a": "true", "architectures/armeabi-v7a": "true", "architectures/x86": "false", "architectures/x86_64": "false"}, {})


def preset(klasor, ortam, kesin, bossa):
    """export_presets.cfg içinde o ortamın ayarına değerleri yazar"""
    y = Path(klasor) / "export_presets.cfg"; m = y.read_text("utf-8") if y.is_file() else ""
    b = re.split(r"(?m)^(?=\[preset\.\d+(?:\.options)?\]\s*$)", m); no = next((re.match(r"\[preset\.(\d+)\]", x)[1] for x in b if re.match(r"\[preset\.\d+\]", x) and re.search(rf'(?m)^platform="{ortam}"', x)), None)
    if no is None:
        no = str(1 + max([int(x) for x in re.findall(r"(?m)^\[preset\.(\d+)\]", m)] or [-1]))
        b += [f'\n[preset.{no}]\n\nname="{ortam}"\nplatform="{ortam}"\nrunnable=true\ndedicated_server=false\ncustom_features=""\nexport_filter="all_resources"\ninclude_filter=""\nexclude_filter=""\nexport_path=""\nscript_export_mode=2\n\n', f"[preset.{no}.options]\n\n"]
    ad = next(re.search(r'(?m)^name="(.*)"', x)[1] for x in b if x.lstrip().startswith(f"[preset.{no}]"))
    def koy(x, k, v, hep=True):
        eski = re.search(rf"(?m)^{re.escape(k)}=(.*)$", x)
        if eski: return x[:eski.start()] + f"{k}={v}" + x[eski.end():] if hep or eski[1] in ('""', "") else x
        return x.rstrip("\n") + f"\n{k}={v}\n\n"
    for i, x in enumerate(b):
        if x.lstrip().startswith(f"[preset.{no}.options]"):
            for k, v in kesin.items(): x = koy(x, k, v)
            for k, v in bossa.items(): x = koy(x, k, v, False)
            b[i] = x
    y.write_text("".join(b), "utf-8"); return ad


def godot(tarif, klasor):
    """Godot'un iOS dışa aktarma ayarını hazırlar, yoksa ekler. Yazdığı: ayarın adı."""
    t = json.load(open(tarif)); kimlik = t.get("secilenKimlik") or t.get("kimlik") or "com.zipa.uygulama"; surum = t.get("secilenSurum") or t.get("surum") or "1.0"
    return preset(klasor, "iOS", {"application/bundle_identifier": json.dumps(kimlik), "application/short_version": json.dumps(surum), "application/version": '"1"', "application/export_project_only": "true", "application/delete_old_export_files_unconditionally": "true"}, {"application/app_store_team_id": '"0000000000"'})


def izin(tarif, ayarlar, app, cikti, yetki):
    t = json.load(open(tarif)); app = Path(app); os.makedirs(yetki, exist_ok=True); sonuc = {}
    bilgi = lambda p: plistlib.load(open(p / "Info.plist", "rb"))
    eski, yeni = bilgi(app)["CFBundleIdentifier"], t.get("secilenKimlik") or (t.get("kimlik") if t.get("cerceve") else "") or ""
    hedefler = {}
    for x in json.load(open(ayarlar)):
        b = x.get("buildSettings", {}); hedefler.setdefault(b.get("WRAPPER_NAME") or b.get("FULL_PRODUCT_NAME"), b)
    for p in [app, *sorted(app.glob("PlugIns/*.appex")), *sorted(app.glob("Extensions/*.appex"))]:
        i = bilgi(p)
        # Eklentinin kimliği uygulamanınkiyle başlamak zorunda, birlikte değişir
        if yeni and yeni != eski and (i["CFBundleIdentifier"] + ".").startswith(eski + "."):
            i["CFBundleIdentifier"] = yeni + i["CFBundleIdentifier"][len(eski):]
        secilen = t.get("secilenAd") or (t.get("ad") if t.get("cerceve") else "")
        if p == app and secilen:
            i["CFBundleDisplayName"] = secilen
        plistlib.dump(i, open(p / "Info.plist", "wb"), fmt=plistlib.FMT_BINARY)
        b = hedefler.get(p.name, {}); y = b.get("CODE_SIGN_ENTITLEMENTS")
        if y:
            d = Path(b.get("SRCROOT") or ".") / y
            if d.is_file():
                e = ac(plistlib.load(open(d, "rb")), {**b, "PRODUCT_BUNDLE_IDENTIFIER": i["CFBundleIdentifier"]})
                sonuc["" if p == app else p.relative_to(app).as_posix()] = e; plistlib.dump(e, open(Path(yetki) / (p.name + ".plist"), "wb"))
    json.dump(sonuc, open(cikti, "w"), ensure_ascii=False)


if __name__ == "__main__":
    r = {"sema": sema, "yalin": yalin, "kabuk": kabuk, "godot": godot, "ac": ac_zip, "kabuk-android": kabuk_android, "godot-android": godot_android, "izin": izin}[sys.argv[1]](*sys.argv[2:])
    if r:
        print(r)
