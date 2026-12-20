package com.dompetku.dompetku

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Shortcut "Dompetku": ringkasan hari ini + numpad pemasukan/pengeluaran
 * langsung di home screen. Logika tombol ada di [WidgetActionReceiver].
 */
class DompetWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, WidgetRenderer.full(context, widgetData))
        }
    }
}
