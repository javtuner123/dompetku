package com.dompetku.dompetku

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Kategori — key HARUS sama dengan lib/data/models.dart */
data class Cat(val key: String, val name: String)

object WidgetRenderer {
    val expenseCats = listOf(
        Cat("makan", "Makan"), Cat("kopi", "Kopi & Jajan"),
        Cat("transport", "Transport"), Cat("belanja", "Belanja"),
        Cat("tagihan", "Tagihan"), Cat("hiburan", "Hiburan"),
        Cat("kesehatan", "Kesehatan"), Cat("pendidikan", "Pendidikan"),
        Cat("keluarga", "Keluarga"), Cat("lainnya", "Lainnya"),
    )
    val incomeCats = listOf(
        Cat("gaji", "Gaji"), Cat("freelance", "Freelance"),
        Cat("bonus", "Bonus"), Cat("investasi", "Hasil Investasi"),
        Cat("masuk_lain", "Lainnya"),
    )

    fun input(ctx: Context): SharedPreferences =
        ctx.getSharedPreferences("dompet_widget_input", Context.MODE_PRIVATE)

    fun formatRp(v: Long): String =
        NumberFormat.getInstance(Locale("in", "ID")).format(v)

    /** Aksi ke receiver internal (tidak di-export). */
    fun action(ctx: Context, path: String): PendingIntent {
        val intent = Intent(ctx, WidgetActionReceiver::class.java)
            .setAction(WidgetActionReceiver.ACTION)
            .setData(Uri.parse("dompetku-w://$path"))
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(ctx, path.hashCode(), intent, flags)
    }

    fun ids(ctx: Context): IntArray = AppWidgetManager.getInstance(ctx)
        .getAppWidgetIds(ComponentName(ctx, DompetWidgetProvider::class.java))

    /** Tampilan lengkap (dipanggil saat data dari Dart berubah). */
    fun full(ctx: Context, data: SharedPreferences = HomeWidgetPlugin.getData(ctx)): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.dompet_widget)
        val t = WidgetTheme.of(ctx)
        applyTheme(v, t)
        val loggedIn = data.getString("logged_in", "false") == "true"
        v.setViewVisibility(R.id.content, if (loggedIn) View.VISIBLE else View.GONE)
        v.setViewVisibility(R.id.login_needed, if (loggedIn) View.GONE else View.VISIBLE)
        val openApp = HomeWidgetLaunchIntent.getActivity(
            ctx, MainActivity::class.java, Uri.parse("dompetku://open"))
        v.setOnClickPendingIntent(R.id.login_needed, openApp)
        if (!loggedIn) return v

        // ---- Ringkasan hari ini ----
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val stale = data.getString("data_date", today) != today
        v.setTextViewText(R.id.today_spent, if (stale) "Rp 0" else data.getString("today_spent", "Rp 0"))
        v.setTextViewText(R.id.safe_daily, data.getString("safe_daily", "Batas aman"))
        val balance = data.getString("balance_line", "") ?: ""
        v.setTextViewText(R.id.balance_line, balance)
        v.setViewVisibility(R.id.balance_line, if (balance.isEmpty()) View.GONE else View.VISIBLE)
        val progress = if (stale) 0 else data.getString("progress", "0")?.toIntOrNull() ?: 0
        val over = !stale && data.getString("over", "false") == "true"
        v.tint(R.id.bar_fill, if (over) t.coral else t.accent)
        v.setInt(R.id.bar_fill, "setImageLevel", if (over) 10_000 else progress * 100)
        v.setOnClickPendingIntent(R.id.header, HomeWidgetLaunchIntent.getActivity(
            ctx, MainActivity::class.java, Uri.parse("dompetku://audit")))
        v.setOnClickPendingIntent(R.id.open_app, openApp)

        // ---- Tombol: buka pop-up input (keyboard HP) ----
        v.setOnClickPendingIntent(R.id.btn_expense, quickInput(ctx, "expense"))
        v.setOnClickPendingIntent(R.id.btn_income, quickInput(ctx, "income"))
        v.setOnClickPendingIntent(R.id.btn_voice, quickInput(ctx, "voice"))

        applyInput(ctx, v, data)
        return v
    }

    private fun RemoteViews.tint(id: Int, color: Int) = setInt(id, "setColorFilter", color)

    /** Warnai semua bagian sesuai tema yang dipilih di aplikasi. */
    private fun applyTheme(v: RemoteViews, t: WidgetTheme) {
        v.tint(R.id.w_bg, t.surface)
        v.tint(R.id.bar_track, t.surface2)
        v.tint(R.id.open_bg, t.surface2)
        v.tint(R.id.btn_expense_bg, t.accent)
        v.tint(R.id.btn_income_bg, t.mint)
        v.tint(R.id.btn_voice_bg, t.surface2)
        v.tint(R.id.btn_voice_icon, t.text)
        for (id in intArrayOf(R.id.today_spent, R.id.open_icon, R.id.balance_line, R.id.login_title))
            v.setTextColor(id, t.text)
        for (id in intArrayOf(R.id.spent_label, R.id.safe_daily, R.id.login_hint))
            v.setTextColor(id, t.muted)
        for (id in intArrayOf(R.id.btn_expense_text, R.id.btn_income_text))
            v.setTextColor(id, t.on)
    }

    /** Hanya bagian input — dipakai untuk update parsial (tanpa kedip). */
    fun partial(ctx: Context): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.dompet_widget)
        applyInput(ctx, v, HomeWidgetPlugin.getData(ctx))
        return v
    }

    /** Pop-up input native di atas home screen. */
    fun quickInput(ctx: Context, type: String): PendingIntent {
        val intent = Intent(ctx, QuickInputActivity::class.java)
            .putExtra(QuickInputActivity.EXTRA_TYPE, type)
            .setData(Uri.parse("dompetku-quick://$type"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getActivity(ctx, type.hashCode(), intent, flags)
    }

    /** Hanya baris status — update parsial, tanpa kedip. */
    private fun applyInput(ctx: Context, v: RemoteViews, data: SharedPreferences) {
        val inp = input(ctx)
        val t = WidgetTheme.of(ctx)
        val now = System.currentTimeMillis()
        val localAt = inp.getLong("status_at", 0L)
        val lastAt = data.getString("last_action_at", "0")?.toLongOrNull() ?: 0L
        val until = data.getString("last_action_until", "0")?.toLongOrNull() ?: 0L
        val last = data.getString("last_action", "") ?: ""
        // Baris status hanya informasi; mengetuknya membuka aplikasi
        // (tidak ada lagi "ketuk untuk batal" yang mudah tersentuh).
        val open = HomeWidgetLaunchIntent.getActivity(
            ctx, MainActivity::class.java, Uri.parse("dompetku://open"))
        v.setOnClickPendingIntent(R.id.status, open)
        when {
            localAt > lastAt && now - localAt < 20_000 -> {
                v.setTextViewText(R.id.status, inp.getString("status", ""))
                v.setTextColor(R.id.status, if (inp.getBoolean("status_err", false)) t.coral else t.muted)
            }
            last.isNotEmpty() && now < until -> {
                v.setTextViewText(R.id.status, last)
                v.setTextColor(R.id.status, t.accent)
            }
            else -> {
                v.setTextViewText(R.id.status, "Ketuk tombol untuk mencatat")
                v.setTextColor(R.id.status, t.faint)
            }
        }
    }
}
