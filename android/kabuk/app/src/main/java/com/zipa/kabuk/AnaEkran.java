package com.zipa.kabuk;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.GeolocationPermissions;
import android.webkit.JsPromptResult;
import android.webkit.JsResult;
import android.webkit.MimeTypeMap;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.EditText;
import android.widget.FrameLayout;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Web projesinin Android kabuğu: paketteki web klasörünü tam ekran açar. Dosyalar https://localhost adresinden sunulur, modüller, fetch ve localStorage çalışır. */
public class AnaEkran extends Activity {
    private WebView w;
    private ValueCallback<Uri[]> dosyaBekleyen;
    private Runnable izinSonra;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        w = new WebView(this); w.setBackgroundColor(Color.TRANSPARENT);
        WebSettings s = w.getSettings(); s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true); s.setMediaPlaybackRequiresUserGesture(false); s.setAllowFileAccess(false); s.setTextZoom(100);
        FrameLayout k = new FrameLayout(this); k.addView(w, new FrameLayout.LayoutParams(-1, -1)); setContentView(k);
        // Yeni Android sürümlerinde sayfa üst çubuğun ve klavyenin altında kalmasın
        if (Build.VERSION.SDK_INT >= 30) k.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() { @Override public WindowInsets onApplyWindowInsets(View v, WindowInsets i) {
            android.graphics.Insets x = i.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime()); v.setPadding(x.left, x.top, x.right, x.bottom); return WindowInsets.CONSUMED; } });
        w.setWebViewClient(new Sayfa()); w.setWebChromeClient(new Pencereler());
        if (b != null) w.restoreState(b); else w.loadUrl("https://localhost/");
    }
    @Override protected void onSaveInstanceState(Bundle b) { super.onSaveInstanceState(b); w.saveState(b); }
    @Override protected void onPause() { super.onPause(); w.onPause(); }
    @Override protected void onResume() { super.onResume(); w.onResume(); }
    @Override public void onBackPressed() { if (w.canGoBack()) w.goBack(); else super.onBackPressed(); }
    @Override protected void onActivityResult(int no, int sonuc, Intent v) { if (no == 1 && dosyaBekleyen != null) { dosyaBekleyen.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(sonuc, v)); dosyaBekleyen = null; } }
    @Override public void onRequestPermissionsResult(int no, String[] p, int[] s) { Runnable r = izinSonra; izinSonra = null; if (r != null) r.run(); }

    private boolean izinVar(String p) { return checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED; }
    private boolean bildirilen(String p) { try { PackageInfo i = getPackageManager().getPackageInfo(getPackageName(), PackageManager.GET_PERMISSIONS); return i.requestedPermissions != null && Arrays.asList(i.requestedPermissions).contains(p); } catch (Exception e) { return false; } }
    private void izinAl(List<String> l, Runnable sonra) { List<String> e = new ArrayList<>(); for (String p : l) if (bildirilen(p) && !izinVar(p)) e.add(p); if (e.isEmpty()) sonra.run(); else { izinSonra = sonra; requestPermissions(e.toArray(new String[0]), 2); } }

    private class Sayfa extends WebViewClient {
        private final Map<String, String> turler = new HashMap<>();
        Sayfa() { String[] t = { "js", "text/javascript", "mjs", "text/javascript", "json", "application/json", "webmanifest", "application/manifest+json", "wasm", "application/wasm", "svg", "image/svg+xml", "woff", "font/woff", "woff2", "font/woff2", "html", "text/html", "css", "text/css", "glb", "model/gltf-binary" }; for (int i = 0; i < t.length; i += 2) turler.put(t[i], t[i + 1]); }
        private byte[] oku(String y) { try (InputStream g = getAssets().open("web/" + y)) { ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[65536]; int n; while ((n = g.read(b)) > 0) o.write(b, 0, n); return o.toByteArray(); } catch (IOException e) { return null; } }
        @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl(); if (!"https".equals(u.getScheme()) || !"localhost".equals(u.getHost())) return null;
            String y = u.getPath() == null ? "" : u.getPath().replaceAll("^/+", ""); if (y.isEmpty() || y.endsWith("/")) y += "index.html";
            byte[] b = y.contains("..") ? null : oku(y); String son = y.substring(y.lastIndexOf('/') + 1);
            if (b == null && !son.contains(".")) { for (String x : new String[] { y + "/index.html", y + ".html", "index.html" }) if ((b = oku(x)) != null) { y = x; break; } } // tek sayfalık uygulamaların iç adresleri
            Map<String, String> h = new HashMap<>(); h.put("Cache-Control", "no-cache"); h.put("Accept-Ranges", "bytes");
            if (b == null) return new WebResourceResponse("text/plain", "utf-8", 404, "Yok", h, new ByteArrayInputStream(new byte[0]));
            String e = y.substring(y.lastIndexOf('.') + 1).toLowerCase(), t = turler.containsKey(e) ? turler.get(e) : MimeTypeMap.getSingleton().getMimeTypeFromExtension(e); if (t == null) t = "application/octet-stream";
            String ar = r.getRequestHeaders().get("Range"); int a = 0, z = b.length - 1; boolean parca = false; // ses ve video parça parça istenir
            if (ar != null && ar.matches("bytes=\\d+-\\d*")) { String[] p = ar.substring(6).split("-"); try { a = Integer.parseInt(p[0]); if (p.length > 1) z = Math.min(z, Integer.parseInt(p[1])); parca = a <= z; } catch (NumberFormatException x) { a = 0; } }
            if (parca) h.put("Content-Range", "bytes " + a + "-" + z + "/" + b.length); else { a = 0; z = b.length - 1; }
            h.put("Content-Length", String.valueOf(z - a + 1));
            return new WebResourceResponse(t, t.startsWith("text/") ? "utf-8" : null, parca ? 206 : 200, parca ? "Partial Content" : "OK", h, new ByteArrayInputStream(b, a, z - a + 1));
        }
        /** Dış bağlantılar tarayıcıda açılır */
        @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl(); if ("localhost".equals(u.getHost()) || !r.isForMainFrame() || Arrays.asList("about", "blob", "data").contains(String.valueOf(u.getScheme()))) return false;
            try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (ActivityNotFoundException | SecurityException ignored) { } return true;
        }
        @Override public boolean onRenderProcessGone(WebView v, android.webkit.RenderProcessGoneDetail d) { recreate(); return true; }
    }
    private class Pencereler extends WebChromeClient {
        private AlertDialog.Builder pencere(String m, final JsResult r) { return new AlertDialog.Builder(AnaEkran.this).setMessage(m).setOnCancelListener(d -> r.cancel()); }
        @Override public boolean onJsAlert(WebView v, String u, String m, JsResult r) { pencere(m, r).setPositiveButton("Tamam", (d, i) -> r.confirm()).show(); return true; }
        @Override public boolean onJsConfirm(WebView v, String u, String m, JsResult r) { pencere(m, r).setPositiveButton("Tamam", (d, i) -> r.confirm()).setNegativeButton("Vazgeç", (d, i) -> r.cancel()).show(); return true; }
        @Override public boolean onJsPrompt(WebView v, String u, String m, String y, JsPromptResult r) { EditText e = new EditText(AnaEkran.this); e.setText(y); pencere(m, r).setView(e).setPositiveButton("Tamam", (d, i) -> r.confirm(e.getText().toString())).setNegativeButton("Vazgeç", (d, i) -> r.cancel()).show(); return true; }
        @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> c, FileChooserParams p) {
            if (dosyaBekleyen != null) dosyaBekleyen.onReceiveValue(null); dosyaBekleyen = c;
            try { startActivityForResult(p.createIntent(), 1); return true; } catch (ActivityNotFoundException e) { dosyaBekleyen = null; return false; }
        }
        @Override public void onPermissionRequest(PermissionRequest r) {
            List<String> l = new ArrayList<>(); for (String x : r.getResources()) { if (x.equals(PermissionRequest.RESOURCE_VIDEO_CAPTURE)) l.add(Manifest.permission.CAMERA); if (x.equals(PermissionRequest.RESOURCE_AUDIO_CAPTURE)) l.add(Manifest.permission.RECORD_AUDIO); }
            if (l.isEmpty()) { r.deny(); return; }
            izinAl(l, () -> { for (String p : l) if (!izinVar(p)) { r.deny(); return; } r.grant(r.getResources()); });
        }
        @Override public void onGeolocationPermissionsShowPrompt(String o, GeolocationPermissions.Callback c) { String p = Manifest.permission.ACCESS_FINE_LOCATION; izinAl(Arrays.asList(p, Manifest.permission.ACCESS_COARSE_LOCATION), () -> c.invoke(o, izinVar(p) || izinVar(Manifest.permission.ACCESS_COARSE_LOCATION), false)); }
    }
}
