package com.yiming.jkbms

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

enum class ThemeMode(val label: String, val desc: String) {
    System("跟随系统", "跟随手机的深浅色设置，白天亮、夜里暗。"),
    Light("白天", "始终使用明亮界面，户外强光下更清楚。"),
    Dark("夜间", "始终使用深色界面，机房夜里不刺眼。")
}

/** 轻量设置存储：外观模式 + 采集频率，落在 SharedPreferences 里。 */
object AppPrefs {
    private const val FILE = "jk_settings"
    private const val KEY_THEME = "theme_mode"
    private const val KEY_POLL = "poll_ms"

    const val DEFAULT_POLL = 1000L
    val POLL_CHOICES = listOf(1000L, 400L, 250L)

    var themeMode by mutableStateOf(ThemeMode.System)
        private set

    var pollMs by mutableStateOf(DEFAULT_POLL)
        private set

    private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val sp = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        themeMode = when (sp.getString(KEY_THEME, null)) {
            "light" -> ThemeMode.Light
            "dark" -> ThemeMode.Dark
            else -> ThemeMode.System
        }
        val saved = sp.getLong(KEY_POLL, DEFAULT_POLL)
        pollMs = if (saved in POLL_CHOICES) saved else DEFAULT_POLL
    }

    fun setTheme(context: Context, mode: ThemeMode) {
        themeMode = mode
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit()
            .putString(
                KEY_THEME,
                when (mode) {
                    ThemeMode.Light -> "light"
                    ThemeMode.Dark -> "dark"
                    ThemeMode.System -> "system"
                }
            )
            .apply()
    }

    fun setPoll(context: Context, millis: Long) {
        pollMs = millis
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit()
            .putLong(KEY_POLL, millis)
            .apply()
    }
}
