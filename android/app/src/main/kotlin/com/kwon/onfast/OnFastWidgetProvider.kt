package com.kwon.onfast

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.NumberFormat
import java.util.Calendar
import java.util.Locale
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.roundToLong

class OnFastWidgetProvider : HomeWidgetProvider() {

    private data class WidgetDisplayState(
        val title: String,
        val headline: String,
        val subline: String,
        val percent: Int,
        val emoji: String
    )

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        scheduleNextMidnightRefresh(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelScheduledRefresh(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)

        when (intent.action) {
            ACTION_WIDGET_REFRESH,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val widgetIds = appWidgetManager.getAppWidgetIds(
                    ComponentName(context, OnFastWidgetProvider::class.java)
                )
                if (widgetIds.isNotEmpty()) {
                    onUpdate(context, appWidgetManager, widgetIds, HomeWidgetPlugin.getData(context))
                } else {
                    cancelScheduledRefresh(context)
                }
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val state = resolveDisplayState(context, widgetData)

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.on_fast_widget).apply {
                setTextViewText(R.id.widget_title, state.title)
                setTextViewText(R.id.widget_headline, state.headline)
                setTextViewText(R.id.widget_subline, state.subline)
                setTextViewText(R.id.widget_emoji, state.emoji)
                setProgressBar(R.id.widget_progress_bar, 100, state.percent, false)

                val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java
                )
                setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }

        if (appWidgetIds.isNotEmpty()) {
            scheduleNextMidnightRefresh(context)
        }
    }

    private fun resolveDisplayState(
        context: Context,
        widgetData: SharedPreferences
    ): WidgetDisplayState {
        val lang = widgetData.getString("widget_lang", null) ?: resolveSystemLang(context)
        val appTitle = widgetData.getString("widget_title", null) ?: context.getString(R.string.app_name)
        val primaryMode = widgetData.getString("widget_primary_mode", null)

        if (primaryMode == null) {
            return WidgetDisplayState(
                title = appTitle,
                headline = widgetData.getString("widget_headline", null) ?: emptyHeadline(lang),
                subline = widgetData.getString("widget_subline", null) ?: emptySubline(lang),
                percent = widgetData.getIntCompat("widget_progress_percent", 0).coerceIn(0, 100),
                emoji = widgetData.getString("widget_emoji", null) ?: "🛡️"
            )
        }

        val primaryTitle = widgetData.getString("widget_primary_title", null) ?: appTitle
        val currency = widgetData.getString("widget_currency", null) ?: when (lang) {
            "ja" -> "JPY"
            "en" -> "USD"
            else -> "KRW"
        }
        val unitCost = widgetData.getDoubleCompat("widget_primary_unit_cost", 0.0)
        val baseSaved = widgetData.getDoubleCompat("widget_base_saved", 0.0)
        val emoji = widgetData.getString("widget_emoji", null) ?: "🛡️"

        if (primaryMode == "counter") {
            val resistCount = widgetData.getIntCompat("widget_primary_resist_count", 0).coerceAtLeast(0)
            val savedText = formatCurrency(baseSaved, currency)
            val headline = if (baseSaved > 0.0) {
                when (lang) {
                    "ja" -> "$primaryTitle ${resistCount}回我慢 · $savedText 節約"
                    "en" -> "$primaryTitle $resistCount resisted · $savedText saved"
                    else -> "$primaryTitle ${resistCount}회 방어 · $savedText 절약"
                }
            } else {
                when (lang) {
                    "ja" -> "$primaryTitle ${resistCount}回我慢"
                    "en" -> "$primaryTitle · $resistCount resisted"
                    else -> "$primaryTitle ${resistCount}회 방어"
                }
            }
            val (nextTarget, progressPct) = computeCounterMilestone(resistCount)
            val subline = when (lang) {
                "ja" -> "次の目標 ${nextTarget}回 ($progressPct%)"
                "en" -> "Next goal: $nextTarget ($progressPct%)"
                else -> "다음 목표 ${nextTarget}회 ($progressPct%)"
            }
            return WidgetDisplayState(
                title = appTitle,
                headline = headline,
                subline = subline,
                percent = progressPct,
                emoji = emoji
            )
        }

        // Timer mode: compute live elapsed time & live savings even across midnight without opening app
        val startedAtMs = widgetData.getLongCompat("widget_primary_started_at_ms", 0L)
        val nowMs = System.currentTimeMillis()
        val elapsedSeconds = if (startedAtMs > 0L) max(0L, (nowMs - startedAtMs) / 1000L) else 0L
        val elapsedDays = elapsedSeconds / 86400L
        val elapsedHours = (elapsedSeconds % 86400L) / 3600L

        val liveSaved = baseSaved + (elapsedSeconds.toDouble() / 86400.0) * unitCost
        val savedText = formatCurrency(liveSaved, currency)
        val durationShort = when {
            elapsedDays >= 1L -> when (lang) {
                "ja" -> "${elapsedDays}日"
                "en" -> "${elapsedDays}d"
                else -> "${elapsedDays}일"
            }
            else -> when (lang) {
                "ja" -> "${elapsedHours}時間"
                "en" -> "${elapsedHours}h"
                else -> "${elapsedHours}시간"
            }
        }

        val headline = if (liveSaved > 0.0) {
            when (lang) {
                "ja" -> "$primaryTitle $durationShort · $savedText 節約"
                "en" -> "$primaryTitle $durationShort · $savedText saved"
                else -> "$primaryTitle $durationShort · $savedText 절약"
            }
        } else {
            when (lang) {
                "ja" -> "$primaryTitle $durationShort 継続中"
                "en" -> "$primaryTitle · $durationShort strong"
                else -> "$primaryTitle $durationShort 버티는 중"
            }
        }

        val (nextLabel, progressPct) = computeTimerMilestone(elapsedSeconds, lang)
        val subline = when (lang) {
            "ja" -> "次の目標 $nextLabel ($progressPct%)"
            "en" -> "Next milestone: $nextLabel ($progressPct%)"
            else -> "다음 목표 $nextLabel ($progressPct%)"
        }

        return WidgetDisplayState(
            title = appTitle,
            headline = headline,
            subline = subline,
            percent = progressPct,
            emoji = emoji
        )
    }

    private fun computeTimerMilestone(elapsedSeconds: Long, lang: String): Pair<String, Int> {
        val milestonesDays = longArrayOf(1, 3, 7, 14, 30, 60, 100, 180, 365)
        var prevSec = 0L
        for (d in milestonesDays) {
            val targetSec = d * 86400L
            if (elapsedSeconds < targetSec) {
                val pct = if (targetSec > prevSec) {
                    (((elapsedSeconds - prevSec).toDouble() / (targetSec - prevSec).toDouble()) * 100.0)
                        .toInt()
                        .coerceIn(0, 100)
                } else 0
                val label = when (lang) {
                    "ja" -> "${d}日"
                    "en" -> "${d}d"
                    else -> "${d}일"
                }
                return label to pct
            }
            prevSec = targetSec
        }
        val years = (elapsedSeconds / (365L * 86400L)) + 1L
        val prevYearSec = (years - 1L) * 365L * 86400L
        val nextYearSec = years * 365L * 86400L
        val pct = (((elapsedSeconds - prevYearSec).toDouble() / (nextYearSec - prevYearSec).toDouble()) * 100.0)
            .toInt()
            .coerceIn(0, 100)
        val label = when (lang) {
            "ja" -> "${years * 365L}日"
            "en" -> "${years * 365L}d"
            else -> "${years * 365L}일"
        }
        return label to pct
    }

    private fun computeCounterMilestone(count: Int): Pair<Int, Int> {
        val targets = intArrayOf(1, 3, 5, 10, 20, 30, 50, 100, 200, 365)
        var prev = 0
        for (t in targets) {
            if (count < t) {
                val pct = if (t > prev) (((count - prev).toDouble() / (t - prev).toDouble()) * 100.0).toInt().coerceIn(0, 100) else 0
                return t to pct
            }
            prev = t
        }
        val next = ((count / 100) + 1) * 100
        val base = next - 100
        val pct = (((count - base).toDouble() / 100.0) * 100.0).toInt().coerceIn(0, 100)
        return next to pct
    }

    private fun formatCurrency(amount: Double, currency: String): String {
        val safe = if (amount < 0.0) 0.0 else amount
        return when (currency) {
            "JPY" -> {
                val rounded = floor(safe).roundToLong()
                "¥${NumberFormat.getIntegerInstance(Locale.US).format(rounded)}"
            }
            "USD" -> {
                if (safe == floor(safe)) {
                    "$${NumberFormat.getIntegerInstance(Locale.US).format(safe.toLong())}"
                } else {
                    String.format(Locale.US, "$%.2f", safe)
                }
            }
            else -> {
                val rounded = floor(safe).roundToLong()
                "₩${NumberFormat.getIntegerInstance(Locale.US).format(rounded)}"
            }
        }
    }

    private fun emptyHeadline(lang: String): String = when (lang) {
        "ja" -> "チャレンジを始めましょう"
        "en" -> "Start your first challenge"
        else -> "첫 챌린지를 시작해보세요"
    }

    private fun emptySubline(lang: String): String = when (lang) {
        "ja" -> "タップしてアプリを開く"
        "en" -> "Tap to open app"
        else -> "탭해서 참기 기록 시작하기"
    }

    private fun resolveSystemLang(context: Context): String {
        val locale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            context.resources.configuration.locales[0]
        } else {
            @Suppress("DEPRECATION")
            context.resources.configuration.locale
        }
        return when (locale.language) {
            "ko", "ja" -> locale.language
            else -> "en"
        }
    }

    private fun SharedPreferences.getIntCompat(key: String, default: Int): Int {
        return when (val value = all[key]) {
            is Int -> value
            is Long -> value.toInt()
            is Number -> value.toInt()
            else -> default
        }
    }

    private fun SharedPreferences.getLongCompat(key: String, default: Long): Long {
        return when (val value = all[key]) {
            is Long -> value
            is Int -> value.toLong()
            is String -> value.toLongOrNull() ?: default
            is Number -> value.toLong()
            else -> default
        }
    }

    private fun SharedPreferences.getDoubleCompat(key: String, default: Double): Double {
        return when (val value = all[key]) {
            is Double -> value
            is Float -> value.toDouble()
            is String -> value.toDoubleOrNull() ?: default
            is Number -> value.toDouble()
            else -> default
        }
    }

    private fun scheduleNextMidnightRefresh(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pendingIntent = buildRefreshPendingIntent(context)
        val cal = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 5)
            set(Calendar.MILLISECOND, 0)
        }
        val triggerAt = cal.timeInMillis

        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }

        try {
            if (canExact) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            }
        } catch (_: SecurityException) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
        }
    }

    private fun cancelScheduledRefresh(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        alarmManager.cancel(buildRefreshPendingIntent(context))
    }

    private fun buildRefreshPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, OnFastWidgetProvider::class.java).apply {
            action = ACTION_WIDGET_REFRESH
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(context, REQUEST_CODE_REFRESH, intent, flags)
    }

    companion object {
        private const val ACTION_WIDGET_REFRESH = "com.kwon.onfast.ACTION_WIDGET_REFRESH"
        private const val REQUEST_CODE_REFRESH = 5091
    }
}
