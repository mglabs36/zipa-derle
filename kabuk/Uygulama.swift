// Web projesinin iOS kabuğu: paketteki web klasörünü tam ekran açar. Dosyalar kendi adresinden sunulur, böylece modüller, fetch ve localStorage çalışır.
import SwiftUI
import UniformTypeIdentifiers
import WebKit

@main struct Uygulama: App { var body: some Scene { WindowGroup { Sayfa().ignoresSafeArea() } } }

struct Sayfa: UIViewRepresentable {
    static let sema = "uygulama"
    func makeCoordinator() -> Yonetici { Yonetici() }
    func makeUIView(context: Context) -> WKWebView {
        let a = WKWebViewConfiguration()
        a.setURLSchemeHandler(Dosyalar(), forURLScheme: Self.sema)
        a.allowsInlineMediaPlayback = true; a.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: a)
        w.uiDelegate = context.coordinator; w.navigationDelegate = context.coordinator
        w.isOpaque = false; w.backgroundColor = .systemBackground
        w.load(URLRequest(url: URL(string: "\(Self.sema)://localhost/")!))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
}

final class Dosyalar: NSObject, WKURLSchemeHandler {
    private let kok = Bundle.main.bundleURL.appendingPathComponent("web").standardizedFileURL
    private static let turler = ["js": "text/javascript", "mjs": "text/javascript", "wasm": "application/wasm", "json": "application/json", "webmanifest": "application/manifest+json", "svg": "image/svg+xml", "woff": "font/woff", "woff2": "font/woff2", "glb": "model/gltf-binary", "gltf": "model/gltf+json"]
    func webView(_ w: WKWebView, start g: WKURLSchemeTask) {
        guard let adres = g.request.url else { return }
        let fm = FileManager.default; var u = kok.appendingPathComponent(adres.path).standardizedFileURL, klasor: ObjCBool = false
        if fm.fileExists(atPath: u.path, isDirectory: &klasor), klasor.boolValue { u.appendPathComponent("index.html") }
        else if !klasor.boolValue, !fm.fileExists(atPath: u.path), u.pathExtension.isEmpty { // tek sayfalık uygulamaların iç adresleri
            let h = u.appendingPathExtension("html"); u = fm.fileExists(atPath: h.path) ? h : kok.appendingPathComponent("index.html")
        }
        guard u.path.hasPrefix(kok.path + "/"), let v = try? Data(contentsOf: u, options: .mappedIfSafe) else {
            g.didReceive(HTTPURLResponse(url: adres, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil)!); g.didFinish(); return
        }
        let e = u.pathExtension.lowercased()
        var b = ["Content-Type": Self.turler[e] ?? UTType(filenameExtension: e)?.preferredMIMEType ?? "application/octet-stream", "Accept-Ranges": "bytes", "Cache-Control": "no-cache"]
        if b["Content-Type"]!.hasPrefix("text/") { b["Content-Type"]! += "; charset=utf-8" }
        var kod = 200, veri = v
        // Ses ve video parça parça istenir
        if let r = g.request.value(forHTTPHeaderField: "Range"), r.hasPrefix("bytes="), !v.isEmpty {
            let p = r.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false), ilk = p.first.flatMap { Int($0) }, son = p.count > 1 ? Int(p[1]) : nil
            let a = ilk ?? max(0, v.count - (son ?? 0)), z = ilk == nil ? v.count - 1 : min(son ?? v.count - 1, v.count - 1)
            if a <= z { kod = 206; veri = v.subdata(in: a..<(z + 1)); b["Content-Range"] = "bytes \(a)-\(z)/\(v.count)" }
        }
        b["Content-Length"] = String(veri.count)
        g.didReceive(HTTPURLResponse(url: adres, statusCode: kod, httpVersion: "HTTP/1.1", headerFields: b)!); g.didReceive(veri); g.didFinish()
    }
    func webView(_ w: WKWebView, stop g: WKURLSchemeTask) {}
}

final class Yonetici: NSObject, WKUIDelegate, WKNavigationDelegate {
    /// Dış bağlantılar Safari'de açılır, uygulama kendi sayfasında kalır
    func webView(_ w: WKWebView, decidePolicyFor n: WKNavigationAction, decisionHandler k: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = n.request.url, let s = u.scheme, s != Sayfa.sema, !["about", "blob", "data"].contains(s), n.targetFrame?.isMainFrame ?? true else { return k(.allow) }
        UIApplication.shared.open(u); k(.cancel)
    }
    func webView(_ w: WKWebView, createWebViewWith a: WKWebViewConfiguration, for n: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = n.request.url { if u.scheme == Sayfa.sema { w.load(n.request) } else { UIApplication.shared.open(u) } }
        return nil
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    private func sor(_ w: WKWebView, _ m: String, _ dugmeler: [(String, UIAlertAction.Style, (UIAlertController) -> Void)], yazi: String? = nil, olmazsa: () -> Void) {
        var u = w.window?.rootViewController; while let x = u?.presentedViewController { u = x }
        guard let u else { return olmazsa() }
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        if let yazi { a.addTextField { $0.text = yazi } }
        for (ad, tur, is_) in dugmeler { a.addAction(UIAlertAction(title: ad, style: tur) { [unowned a] _ in is_(a) }) }
        u.present(a, animated: true)
    }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler k: @escaping () -> Void) {
        sor(w, m, [("Tamam", .default, { _ in k() })], olmazsa: k)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler k: @escaping (Bool) -> Void) {
        sor(w, m, [("Vazgeç", .cancel, { _ in k(false) }), ("Tamam", .default, { _ in k(true) })]) { k(false) }
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText t: String?, initiatedByFrame f: WKFrameInfo, completionHandler k: @escaping (String?) -> Void) {
        sor(w, m, [("Vazgeç", .cancel, { _ in k(nil) }), ("Tamam", .default, { a in k(a.textFields?.first?.text) })], yazi: t ?? "") { k(nil) }
    }
}
