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
import java.util.Calendar
import java.util.Locale
import org.json.JSONObject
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
        if (intent.action == Intent.ACTION_TIMEZONE_CHANGED) {
            // سفر: علم دائم يُنهي بيانات قبل التغيّر بصدق حتى فتح
            // التطبيق ومزامنة بطابع أحدث. انتقال DST لا يطلق هذا الحدث.
            HomeWidgetPlugin.getData(context).edit()
                .putLong("widget_tz_changed_at", System.currentTimeMillis())
                .apply()
        }
        when (intent.action) {
            ACTION_REFRESH,
            Intent.ACTION_TIMEZONE_CHANGED,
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

        // مرحلة 1: v2 فقط للعرض. المفاتيح القديمة باقية لرجوع نسخة
        // أقدم، لكنها بلا تاريخ يوم فلا تُعرض هنا أبداً.
        val resolved = resolveV2(widgetData, now)
        val city = resolved?.city ?: "" // لا مدينة قديمة عند المنتهية
        val hijri = resolved?.hijri ?: ""
        val todayPrayers = resolved?.todayLines ?: ""
        val next = resolved?.next

        views.setTextViewText(R.id.widget_city, city)
        views.setTextViewText(R.id.widget_hijri, hijri)
        if (resolved == null) {
            // منتهية: رسالة فقط، بلا صلاة أو متبقٍ أو مواقيت سابق.
            views.setTextViewText(R.id.widget_next_name, "افتح رفيق لتحديث المواقيت")
            views.setTextViewText(R.id.widget_next_time, "")
            views.setTextViewText(R.id.widget_remaining, "")
            views.setViewVisibility(R.id.widget_remaining, View.GONE)
            views.setTextViewText(R.id.widget_today, "افتح رفيق لتحديث المواقيت")
            views.setTextViewText(R.id.widget_updated, "رفيق – مواقيت الصلاة")
        } else {
            if (next != null) {
                views.setTextViewText(R.id.widget_next_name, "الصلاة القادمة: ${next.name}")
                views.setTextViewText(R.id.widget_next_time, next.clock)
                views.setTextViewText(
                    R.id.widget_remaining, formatRemaining(next.epochMillis - now)
                )
                views.setViewVisibility(R.id.widget_remaining, View.VISIBLE)
            } else {
                views.setTextViewText(R.id.widget_next_name, "افتح رفيق لتحديث المواقيت")
                views.setTextViewText(R.id.widget_next_time, "")
                views.setTextViewText(R.id.widget_remaining, "")
                views.setViewVisibility(R.id.widget_remaining, View.GONE)
            }
            views.setTextViewText(R.id.widget_today, todayPrayers)
            views.setTextViewText(
                R.id.widget_updated,
                if (resolved.stale) {
                    if (resolved.updated.isBlank()) "بيانات قديمة – افتح رفيق للتحديث"
                    else "${resolved.updated} – افتح رفيق للتحديث"
                } else resolved.updated.ifBlank { "رفيق – مواقيت الصلاة" }
            )
        }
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
        val next = resolveV2(widgetData, now)?.next
        // أقرب حدث: 30 دقيقة كما هي، أو بعد الصلاة بدقيقة، أو بعد
        // منتصف الليل بقليل حتى يتبدل اليوم دون فتح التطبيق. منبه
        // غير دقيق قد يتأخر في الخمول؛ لا وعد بدقة ثانية.
        val candidates = mutableListOf(now + 30 * 60 * 1000L, nextMidnight(now) + 5000L)
        if (next != null) candidates.add(next.epochMillis + 60 * 1000L)
        val triggerAt = candidates.min()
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

    private data class WidgetDay(val hijri: String, val prayers: List<Triple<UpcomingEntry, Boolean, String>>)

    private data class Resolved(
        val city: String, val hijri: String, val todayLines: String,
        val next: UpcomingEntry?, val stale: Boolean, val updated: String
    )

    private fun dateKey(millis: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = millis }
        // Locale.US ملزمة: أرقام عربية محلية لا تطابق مفتاح Dart.
        return String.format(
            Locale.US, "%04d-%02d-%02d",
            c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH)
        )
    }

    private fun nextMidnight(now: Long): Long =
        Calendar.getInstance().apply {
            timeInMillis = now
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis

    /** null = منتهية. يوم ناقص/تالف يُسقط ولا يُخمَّن. */
    private fun resolveV2(widgetData: SharedPreferences, now: Long): Resolved? {
        val raw = widgetData.getString("widget_days_v2", "") ?: ""
        if (raw.isBlank()) return null
        val root = try { JSONObject(raw) } catch (_: Exception) { return null }
        if (root.optInt("v", -1) != 2 || !root.has("syncedAt")) return null
        val syncedAt = root.optLong("syncedAt", -1L)
        if (syncedAt < 0) return null
        if (widgetData.getLong("widget_tz_changed_at", 0L) > syncedAt) return null
        val days = root.optJSONArray("days") ?: return null
        val valid = sortedMapOf<String, WidgetDay>()
        for (i in 0 until days.length()) {
            val day = days.optJSONObject(i) ?: continue
            val date = day.optString("date")
            val arr = day.optJSONArray("prayers") ?: continue
            if (date.isBlank() || arr.length() != 6) continue
            val prayers = mutableListOf<Triple<UpcomingEntry, Boolean, String>>()
            val keys = mutableSetOf<String>()
            var previous = Long.MIN_VALUE
            var ok = true
            for (j in 0 until arr.length()) {
                val p = arr.optJSONObject(j)
                if (p == null || !p.has("e")) { ok = false; break }
                val epoch = p.optLong("e", -1L)
                val key = p.optString("k"); val name = p.optString("n")
                val clock = p.optString("c")
                if (epoch < 0 || key.isBlank() || name.isBlank() || clock.isBlank() ||
                    dateKey(epoch) != date || epoch <= previous
                ) { ok = false; break }
                previous = epoch; keys.add(key)
                prayers.add(Triple(UpcomingEntry(name, epoch, clock), p.optInt("o", 0) == 1, key))
            }
            if (ok && keys.size == 6 && !valid.containsKey(date)) {
                valid[date] = WidgetDay(day.optString("hijri"), prayers)
            }
        }
        val todayKey = dateKey(now)
        val today = valid[todayKey] ?: return null
        val age = now - syncedAt
        val stale = age < 0 || age > 3L * 24 * 60 * 60 * 1000L
        // القادمة لليوم وغداً المتجاورين فقط: فجوة غد لا تعرض بعد غد.
        val tomorrowKey = dateKey(nextMidnight(now) + 12L * 60 * 60 * 1000L)
        var next: UpcomingEntry? = null
        for (date in listOf(todayKey, tomorrowKey)) {
            val day = valid[date] ?: continue
            next = day.prayers.firstOrNull { it.second && it.first.epochMillis > now }?.first
            if (next != null) break
        }
        return Resolved(
            root.optString("city"), today.hijri,
            today.prayers.joinToString("\n") { "${it.first.name}  ${it.first.clock}" },
            next, stale, root.optString("updated")
        )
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
