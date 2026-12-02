package bd.edu.eastdelta.mediremind.voice

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** One spoken heads-up, shortly before a dose. Times are epoch milliseconds. */
data class VoiceReminder(
    val at: Long,
    val doseAt: Long,
    val title: String,
    val body: String,
    /** What to say; "{minutes}" is replaced by the time left, e.g. "5 minutes". */
    val speech: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("at", at)
        .put("doseAt", doseAt)
        .put("title", title)
        .put("body", body)
        .put("speech", speech)

    companion object {
        fun fromJson(o: JSONObject) = VoiceReminder(
            at = o.getLong("at"),
            doseAt = o.getLong("doseAt"),
            title = o.getString("title"),
            body = o.getString("body"),
            speech = o.getString("speech"),
        )

        fun fromMap(m: Map<String, Any>) = VoiceReminder(
            at = (m.getValue("at") as Number).toLong(),
            doseAt = (m.getValue("doseAt") as Number).toLong(),
            title = m.getValue("title") as String,
            body = m.getValue("body") as String,
            speech = m.getValue("speech") as String,
        )
    }
}

/**
 * Stores the plan of spoken reminders and keeps an alarm set for the next
 * one only: Android allows 500 alarms per app, and the dose notifications
 * already use most of them. Each alarm sets the following one.
 */
object VoiceReminders {
    private const val PREFS = "voice_reminders"
    private const val KEY_PLAN = "plan"
    private const val KEY_ENABLED = "enabled"

    fun isEnabled(context: Context): Boolean = prefs(context).getBoolean(KEY_ENABLED, true)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
        arm(context)
    }

    fun replaceAll(context: Context, plan: List<VoiceReminder>) {
        save(context, plan)
        arm(context)
    }

    /** Removes the reminders whose time has come and returns those still worth saying. */
    fun takeDue(context: Context): List<VoiceReminder> {
        val now = System.currentTimeMillis()
        val (due, later) = load(context).partition { it.at <= now }
        save(context, later)
        // If the phone was off or the alarm came late, the dose's own
        // notification has already rung: say nothing.
        return due.filter { it.doseAt > now }
    }

    /** Sets the alarm for the next reminder, replacing any earlier alarm. */
    fun arm(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, VoiceReminderReceiver::class.java).setAction(VoiceReminderReceiver.ACTION_SPEAK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarms.cancel(pending)
        if (!isEnabled(context)) return

        val now = System.currentTimeMillis()
        val next = load(context).filter { it.doseAt > now }.minByOrNull { it.at } ?: return
        when {
            // Before Android 12, an idle phone allows only one exact-while-idle
            // alarm per 9 minutes, which would delay the dose notification that
            // follows in 5. Alarm-clock alarms do not count towards that.
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S ->
                alarms.setAlarmClock(AlarmManager.AlarmClockInfo(next.at, openApp(context)), pending)
            alarms.canScheduleExactAlarms() ->
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pending)
            // Without "Alarms & reminders" Android will not let us speak from
            // the background, but the heads-up notification still arrives.
            else -> alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pending)
        }
    }

    fun openApp(context: Context): PendingIntent? =
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            PendingIntent.getActivity(
                context,
                0,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(context: Context): List<VoiceReminder> {
        val plan = JSONArray(prefs(context).getString(KEY_PLAN, null) ?: return emptyList())
        return List(plan.length()) { VoiceReminder.fromJson(plan.getJSONObject(it)) }
    }

    private fun save(context: Context, plan: List<VoiceReminder>) {
        val json = JSONArray().apply { plan.forEach { put(it.toJson()) } }
        prefs(context).edit().putString(KEY_PLAN, json.toString()).apply()
    }
}
