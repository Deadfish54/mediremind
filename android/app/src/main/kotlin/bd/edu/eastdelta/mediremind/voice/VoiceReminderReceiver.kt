package bd.edu.eastdelta.mediremind.voice

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Runs when a spoken reminder is due, and sets the alarm again when Android
 * has dropped it (restart, app update) or "Alarms & reminders" is allowed.
 */
class VoiceReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_SPEAK) {
            val due = VoiceReminders.takeDue(context)
            if (VoiceReminders.isEnabled(context)) {
                due.forEach { VoiceReminderService.start(context, it) }
            }
        }
        VoiceReminders.arm(context)
    }

    companion object {
        const val ACTION_SPEAK = "bd.edu.eastdelta.mediremind.SPEAK_REMINDER"
    }
}
