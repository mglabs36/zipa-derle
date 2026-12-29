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
    r = {"sema": sema, "yalin": yalin, "kabuk": kabuk, "izin": izin}[sys.argv[1]](*sys.argv[2:])
    if r:
        print(r)
