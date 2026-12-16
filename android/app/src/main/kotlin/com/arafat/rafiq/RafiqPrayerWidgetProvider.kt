package com.arafat.rafiq

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * ويدجت صلاة رفيق على الشاشة الرئيسية (المرحلة السادسة).
 *
 * Dart يحفظ النصوص عبر home_widget، وهذا المستقبل الأصلي يعرضها
 * بـRemoteViews بهوية رفيق الزمردية والذهبية. قائمة `upcoming_entries`
 * («الاسم|epochMillis|الساعة» مفصولة بـ«;») تسمح للويدجت بالتقدّم
 * للصلاة التالية وحساب الوقت المتبقي وحده عند كل تحديث، دون فتح
 * التطبيق. التحديث يأتي من: فتح التطبيق/تغير المواقيت (home_widget)،
 * دورياً كل 30 دقيقة (updatePeriodMillis وهو حد النظام الأدنى)،
 * ومنبه عند وقت الصلاة القادمة، وإعادة تشغيل الهاتف.
 */
class RafiqPrayerWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = buildViews(context, widgetData)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
        scheduleNextRefresh(context, widgetData)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_REFRESH,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, RafiqPrayerWidgetProvider::class.java)
                )
                if (ids.isNotEmpty()) {
                    onUpdate(context, manager, ids, HomeWidgetPlugin.getData(context))
                }
            }
        }
    }

    private fun buildViews(context: Context, widgetData: SharedPreferences): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_prayer)
        val now = System.currentTimeMillis()

        val city = widgetData.getString("city_label", "") ?: ""
        val hijri = widgetData.getString("hijri_label", "") ?: ""
        val todayPrayers = widgetData.getString("today_prayers", "") ?: ""
        val updated = widgetData.getString("updated_label", "") ?: ""

        // الصلاة القادمة فعلاً الآن من القائمة المحفوظة، لا ما كان قادماً
        // وقت آخر فتح للتطبيق.
        val next = parseUpcoming(widgetData.getString("upcoming_entries", "") ?: "")
            .firstOrNull { it.epochMillis > now }

        // لا نص فارغاً أبداً: الويدجت بلا بيانات يعرض هوية رفيق
        // ودعوة فتح التطبيق، لا فراغاً يبدو عطلاً.
        views.setTextViewText(R.id.widget_city, city)
        views.setTextViewText(R.id.widget_hijri, hijri)
        if (next != null) {
            views.setTextViewText(R.id.widget_next_name, "الصلاة القادمة: ${next.name}")
            views.setTextViewText(R.id.widget_next_time, next.clock)
            views.setTextViewText(
                R.id.widget_remaining,
                formatRemaining(next.epochMillis - now)
            )
            views.setViewVisibility(R.id.widget_remaining, View.VISIBLE)
        } else {
            val fallbackName =
                widgetData.getString("next_prayer_name", null)
                    ?.takeIf { it.isNotBlank() }
                    ?: "افتح رفيق لتحديث المواقيت"
            views.setTextViewText(R.id.widget_next_name, fallbackName)
            views.setTextViewText(R.id.widget_next_time, "")
            val remaining = widgetData.getString("remaining_text", "") ?: ""
            views.setTextViewText(R.id.widget_remaining, remaining)
            views.setViewVisibility(
                R.id.widget_remaining,
                if (remaining.isBlank()) View.GONE else View.VISIBLE
            )
        }
        views.setTextViewText(
            R.id.widget_today,
            todayPrayers.ifBlank { "افتح رفيق لتحديث المواقيت" }
        )
        views.setTextViewText(
            R.id.widget_updated,
            updated.ifBlank { "رفيق – مواقيت الصلاة" }
        )
        Log.d(
            TAG,
            "buildViews next=${next?.name} city=$city " +
                "todayBlank=${todayPrayers.isBlank()}"
        )

        // الضغط على الويدجت يفتح التطبيق.
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
        return views
    }

    /**
     * منبه تحديث عند أقرب حدث: بعد دقيقة من الصلاة القادمة (ليتقدّم
     * الويدجت للتالية) أو بعد 30 دقيقة لتجديد «المتبقي»، أيهما أقرب.
     * setAndAllowWhileIdle لا يحتاج إذن منبهات دقيقة لكن النظام قد
     * يؤخره قليلاً في وضع الخمول — حدّ نظام يُذكر للمستخدم بصراحة.
     */
    private fun scheduleNextRefresh(context: Context, widgetData: SharedPreferences) {
        val now = System.currentTimeMillis()
        val next = parseUpcoming(widgetData.getString("upcoming_entries", "") ?: "")
            .firstOrNull { it.epochMillis > now }
        val thirtyMinutes = now + 30 * 60 * 1000L
        val triggerAt = if (next != null) {
            minOf(next.epochMillis + 60 * 1000L, thirtyMinutes)
        } else {
            thirtyMinutes
        }
        val intent = Intent(context, RafiqPrayerWidgetProvider::class.java).apply {
            action = ACTION_REFRESH
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            REFRESH_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAt,
                pendingIntent
            )
        } catch (_: SecurityException) {
            // يبقى التحديث الدوري من النظام وتحديث فتح التطبيق.
        }
    }

    private data class UpcomingEntry(
        val name: String,
        val epochMillis: Long,
        val clock: String
    )

    private fun parseUpcoming(raw: String): List<UpcomingEntry> {
        if (raw.isBlank()) return emptyList()
        return raw.split(";").mapNotNull { entry ->
            val parts = entry.split("|")
            if (parts.size != 3) return@mapNotNull null
            val epoch = parts[1].toLongOrNull() ?: return@mapNotNull null
            UpcomingEntry(parts[0], epoch, parts[2])
        }
    }

    private fun formatRemaining(durationMillis: Long): String {
        val totalMinutes = (durationMillis / 60000L).coerceAtLeast(0)
        val hours = totalMinutes / 60
        val minutes = totalMinutes % 60
        return when {
            hours >= 1 -> "متبقي $hours:${minutes.toString().padStart(2, '0')}"
            minutes >= 1 -> "متبقي $minutes دقيقة"
            else -> "الآن"
        }
    }

    companion object {
        private const val TAG = "RafiqWidget"
        const val ACTION_REFRESH = "com.arafat.rafiq.WIDGET_REFRESH"
        private const val REFRESH_REQUEST_CODE = 6101
    }
}
