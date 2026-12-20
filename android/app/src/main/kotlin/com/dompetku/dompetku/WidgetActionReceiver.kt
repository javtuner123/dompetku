package com.dompetku.dompetku

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetBackgroundIntent

/**
 * Menangani ketukan "batal" di shortcut secara native (instan).
 * exported=false: hanya PendingIntent milik app ini yang bisa memicunya.
 */
class WidgetActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION = "com.dompetku.dompetku.WIDGET_ACTION"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val uri = intent.data ?: return
        val inp = WidgetRenderer.input(context)
        val e = inp.edit()

        when (uri.host) {
            "undo" -> {
                HomeWidgetBackgroundIntent.getBroadcast(context, Uri.parse("dompetku://undo")).send()
                e.putString("status", "Membatalkan…")
                e.putBoolean("status_err", false)
                e.putLong("status_at", System.currentTimeMillis())
            }
            "noop" -> return
            else -> return
        }
        e.commit()

        val mgr = AppWidgetManager.getInstance(context)
        for (id in WidgetRenderer.ids(context)) {
            mgr.partiallyUpdateAppWidget(id, WidgetRenderer.partial(context))
        }
    }
}
