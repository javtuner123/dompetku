package com.dompetku.dompetku

import android.content.Context
import android.content.res.Configuration
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * Warna tema pilihan user untuk shortcut & pop-up input.
 * Dikirim dari Dart (Palette.forWidget di lib/core/theme.dart), urutannya
 * harus sama. Bila belum ada, pakai tema bawaan (gelap, hijau sage).
 */
class WidgetTheme(c: List<Int>, val dark: Boolean) {
    val accent = c[0]
    val on = c[1]
    val mint = c[2]
    val coral = c[3]
    val text = c[4]
    val muted = c[5]
    val faint = c[6]
    val surface = c[7]
    val surface2 = c[8]

    companion object {
        private val DEFAULT = listOf(
            0xFFCBD89F, 0xFF000000, 0xFF93CDA9, 0xFFE8967F, 0xFFF0F0EA,
            0xFFABB0A7, 0xFF868C83, 0xFF1B1F1C, 0xFF272C28,
        ).map { it.toInt() }

        fun of(ctx: Context): WidgetTheme {
            val data = HomeWidgetPlugin.getData(ctx)
            val night = ctx.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            val dark = when (data.getString("theme_mode", "dark")) {
                "light" -> false
                "system" -> night
                else -> true
            }
            val colors = data.getString(if (dark) "theme_dark" else "theme_light", null)
                ?.split(",")?.mapNotNull { it.toLongOrNull()?.toInt() }
            return if (colors != null && colors.size == DEFAULT.size) WidgetTheme(colors, dark)
            else WidgetTheme(DEFAULT, true)
        }
    }
}
