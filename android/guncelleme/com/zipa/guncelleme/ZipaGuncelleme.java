package com.zipa.guncelleme;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.Application;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.widget.ProgressBar;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
import org.json.JSONObject;

/** Zipa'dan yayınlanan yeni sürümü uygulama açılınca haber verir, indirir ve kurulumu Android'e bırakır. İzinsiz hiçbir şey kurmaz. */
public final class ZipaGuncelleme extends ContentProvider implements Application.ActivityLifecycleCallbacks {
    private Activity ekran;
    private long sonBakis;
    private boolean mesgul, izinBekliyor;
    private JSONObject bekleyen;
    private File inen;
    private String adres;

    @Override public boolean onCreate() {
        try {
            Context c = getContext().getApplicationContext();
            Bundle b = c.getPackageManager().getApplicationInfo(c.getPackageName(), PackageManager.GET_META_DATA).metaData;
            adres = b == null ? null : b.getString("zipa.adres");
            if (adres != null && adres.startsWith("https://") && c instanceof Application) ((Application) c).registerActivityLifecycleCallbacks(this);
        } catch (Exception ignored) { }
        return true;
    }

    @Override public void onActivityResumed(Activity a) {
        ekran = a;
        if (izinBekliyor && inen != null) { izinBekliyor = false; if (izinVar(a)) { kur(a); return; } }
        if (mesgul || System.currentTimeMillis() - sonBakis < 3600_000L) return;
        sonBakis = System.currentTimeMillis();
        new Thread(new Runnable() { @Override public void run() { bak(); } }).start();
    }
    @Override public void onActivityPaused(Activity a) { if (ekran == a) ekran = null; }

    private SharedPreferences ayar() { return getContext().getSharedPreferences("zipa_guncelleme", Context.MODE_PRIVATE); }

    private void bak() {
        try {
            HttpURLConnection h = ac(adres + "?t=" + System.currentTimeMillis() / 60000);
            ByteArrayOutputStream o = new ByteArrayOutputStream(); kopyala(h.getInputStream(), o, null, 1 << 20);
            final JSONObject j = new JSONObject(o.toString("UTF-8"));
            Context c = getContext(); PackageInfo p = c.getPackageManager().getPackageInfo(c.getPackageName(), 0);
            final int kod = j.getInt("kod");
            if (kod <= p.versionCode || !j.getString("apk").startsWith("https://") || !c.getPackageName().equals(j.getString("kimlik"))) return;
            // "Sonra" denirse aynı sürüm bir gün sorulmaz
            if (ayar().getInt("sonra", 0) == kod && System.currentTimeMillis() - ayar().getLong("ne", 0) < 86400_000L) return;
            bekleyen = j; ekranda(new Runnable() { @Override public void run() { sor(j, kod); } });
        } catch (Exception ignored) { } // internet yoksa bir sonraki açılışta bakılır
    }

    private AlertDialog.Builder pencere(Activity a) {
        boolean koyu = (a.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        return new AlertDialog.Builder(a, koyu ? android.R.style.Theme_Material_Dialog_Alert : android.R.style.Theme_Material_Light_Dialog_Alert);
    }
    /** O anda açık bir ekran yoksa bir şey göstermez */
    private void ekranda(final Runnable r) {
        final Activity a = ekran; if (a == null) return;
        a.runOnUiThread(new Runnable() { @Override public void run() { if (!a.isFinishing() && ekran == a) try { r.run(); } catch (Exception ignored) { } } });
    }
    private void sor(final JSONObject j, final int kod) {
        String not = j.optString("not", ""), m = "Sürüm " + j.optString("surum") + (not.isEmpty() ? "" : "\n\n" + not);
        pencere(ekran).setTitle("Güncelleme var").setMessage(m).setCancelable(true)
            .setPositiveButton("Güncelle", new DialogInterface.OnClickListener() { @Override public void onClick(DialogInterface d, int w) { indir(j); } })
            .setNegativeButton("Sonra", new DialogInterface.OnClickListener() { @Override public void onClick(DialogInterface d, int w) { ayar().edit().putInt("sonra", kod).putLong("ne", System.currentTimeMillis()).apply(); } }).show();
    }
    private void soyle(final String m) {
        ekranda(new Runnable() { @Override public void run() { pencere(ekran).setTitle("Güncellenemedi").setMessage(m).setPositiveButton("Tamam", null).show(); } });
    }

    private void indir(final JSONObject j) {
        if (mesgul || ekran == null) return; mesgul = true;
        final ProgressBar cubuk = new ProgressBar(ekran, null, android.R.attr.progressBarStyleHorizontal); cubuk.setMax(1000); int p = (int) (24 * ekran.getResources().getDisplayMetrics().density); cubuk.setPadding(p, p, p, p);
        final boolean[] birak = { false };
        final AlertDialog d = pencere(ekran).setTitle("İndiriliyor").setView(cubuk).setCancelable(false).setNegativeButton("Vazgeç", new DialogInterface.OnClickListener() { @Override public void onClick(DialogInterface x, int w) { birak[0] = true; } }).show();
        new Thread(new Runnable() { @Override public void run() {
            try {
                File f = new File(getContext().getCacheDir(), "zipa-guncelleme.apk"); HttpURLConnection h = ac(j.getString("apk")); final long boy = Math.max(1, j.optLong("boy", h.getContentLength()));
                MessageDigest o = MessageDigest.getInstance("SHA-256");
                InputStream g = h.getInputStream(); OutputStream c = new FileOutputStream(f); byte[] b = new byte[65536]; long t = 0; int n;
                try { while ((n = g.read(b)) > 0) { if (birak[0]) { mesgul = false; return; } c.write(b, 0, n); o.update(b, 0, n); t += n; cubuk.setProgress((int) (1000 * t / boy)); } } finally { c.close(); g.close(); }
                StringBuilder s = new StringBuilder(); for (byte x : o.digest()) s.append(String.format("%02x", x));
                if (!s.toString().equals(j.getString("ozet"))) { f.delete(); throw new Exception("Dosya eksik ya da bozuk indi. Yeniden dene."); }
                inen = f; mesgul = false;
                ekranda(new Runnable() { @Override public void run() { if (izinVar(ekran)) kur(ekran); else izinSor(ekran); } });
            } catch (final Exception e) { mesgul = false; soyle(e.getMessage() == null || e.getMessage().startsWith("Unable") ? "İnternet bağlantını kontrol edip yeniden dene." : e.getMessage()); }
            finally { try { d.dismiss(); } catch (Exception ignored) { } }
        } }).start();
    }
    private static boolean izinVar(Context c) { return Build.VERSION.SDK_INT < 26 || c.getPackageManager().canRequestPackageInstalls(); }
    private void izinSor(final Activity a) {
        pencere(a).setTitle("Bir kez izin ver").setMessage("Açılan ekranda \"Bu kaynağa izin ver\"i aç, sonra geri dön. Kurulum kendiliğinden sürer.").setNegativeButton("Vazgeç", null)
            .setPositiveButton("Ayarı aç", new DialogInterface.OnClickListener() { @Override public void onClick(DialogInterface d, int w) { izinBekliyor = true; a.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + a.getPackageName()))); } }).show();
    }

    private void kur(final Activity a) {
        final File f = inen; final Context c = getContext().getApplicationContext();
        new Thread(new Runnable() { @Override public void run() {
            try {
                PackageInstaller y = c.getPackageManager().getPackageInstaller(); PackageInstaller.SessionParams sp = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL); sp.setAppPackageName(c.getPackageName()); sp.setSize(f.length());
                int no = y.createSession(sp); PackageInstaller.Session s = y.openSession(no);
                OutputStream o = s.openWrite("zipa", 0, f.length()); kopyala(new FileInputStream(f), o, s, Long.MAX_VALUE); s.fsync(o); o.close();
                String is = c.getPackageName() + ".ZIPA_KUR"; IntentFilter suz = new IntentFilter(is);
                BroadcastReceiver al = new BroadcastReceiver() { @Override public void onReceive(Context x, Intent i) {
                    int d = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                    if (d == PackageInstaller.STATUS_PENDING_USER_ACTION) { Intent k = i.getParcelableExtra(Intent.EXTRA_INTENT); if (k != null) { k.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); try { (ekran != null ? ekran : c).startActivity(k); } catch (Exception ignored) { } } return; }
                    try { c.unregisterReceiver(this); } catch (Exception ignored) { }
                    if (d == PackageInstaller.STATUS_SUCCESS || d == PackageInstaller.STATUS_FAILURE_ABORTED) return;
                    if (d == PackageInstaller.STATUS_FAILURE_CONFLICT || d == PackageInstaller.STATUS_FAILURE_INCOMPATIBLE) soyle("Telefondaki uygulama başka bir anahtarla imzalanmış. Kurmak için önce onu silmen gerekir; içindeki kayıtlar da silinir.");
                    else if (d == PackageInstaller.STATUS_FAILURE_STORAGE) soyle("Telefonda yeterli yer yok."); else soyle("Android kurulumu tamamlamadı.");
                } };
                if (Build.VERSION.SDK_INT >= 33) c.registerReceiver(al, suz, Context.RECEIVER_NOT_EXPORTED); else c.registerReceiver(al, suz);
                int bayrak = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0);
                s.commit(PendingIntent.getBroadcast(c, no, new Intent(is).setPackage(c.getPackageName()), bayrak).getIntentSender()); s.close();
            } catch (Exception e) { soyle("Kurulum başlatılamadı."); }
        } }).start();
    }

    private static HttpURLConnection ac(String u) throws Exception {
        HttpURLConnection h = (HttpURLConnection) new URL(u).openConnection(); h.setConnectTimeout(15000); h.setReadTimeout(30000); h.setUseCaches(false); h.setRequestProperty("User-Agent", "zipa");
        if (h.getResponseCode() != 200) throw new Exception("Güncelleme dosyasına ulaşılamadı."); return h;
    }
    private static void kopyala(InputStream g, OutputStream c, PackageInstaller.Session s, long ust) throws Exception { byte[] b = new byte[65536]; long t = 0; int n; try { while ((n = g.read(b)) > 0) { c.write(b, 0, n); t += n; if (t > ust) throw new Exception("Çok büyük"); } } finally { g.close(); } }

    @Override public void onActivityCreated(Activity a, Bundle b) { }
    @Override public void onActivityStarted(Activity a) { }
    @Override public void onActivityStopped(Activity a) { }
    @Override public void onActivitySaveInstanceState(Activity a, Bundle b) { }
    @Override public void onActivityDestroyed(Activity a) { }
    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public String getType(Uri u) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
