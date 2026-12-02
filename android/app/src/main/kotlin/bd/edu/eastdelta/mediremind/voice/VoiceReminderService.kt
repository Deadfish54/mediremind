package bd.edu.eastdelta.mediremind.voice

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import bd.edu.eastdelta.mediremind.R

/**
 * Shows a heads-up notification and reads it aloud with the phone's own
 * text-to-speech, so it also works offline and while the app is closed.
 */
class VoiceReminderService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { finish("timed out") }

    private var speaker: VoiceSpeaker? = null
    private var lastStartId = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        val notification = buildNotification(
            this,
            intent?.getStringExtra(EXTRA_TITLE).orEmpty(),
            intent?.getStringExtra(EXTRA_BODY).orEmpty(),
            intent?.getLongExtra(EXTRA_DOSE_AT, 0) ?: 0,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        val english = intent?.getStringExtra(EXTRA_ENGLISH)
        val quietBecause = reasonToStayQuiet()
        if (english == null || quietBecause != null) {
            if (speaker?.isBusy != true) finish(quietBecause ?: "nothing to say")
            return START_NOT_STICKY
        }

        handler.removeCallbacks(giveUp)
        handler.postDelayed(giveUp, MAX_SPEAKING_MS)
        val voice = speaker ?: VoiceSpeaker(this) { finish(it.name) }.also { speaker = it }
        voice.speak(
            VoiceReminders.language(this).lines(english, intent.getStringExtra(EXTRA_BANGLA).orEmpty()),
            pauseMs = CHIME_MS, // let the notification's chime finish first
        )
        return START_NOT_STICKY
    }

    /** Stops the service but leaves the notification for the user to read. */
    private fun finish(reason: String) {
        Log.i(TAG, "finished: $reason")
        handler.removeCallbacks(giveUp)
        stopForeground(STOP_FOREGROUND_DETACH)
        stopSelf(lastStartId)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        speaker?.shutdown()
        speaker = null
        releaseWakeLock()
        super.onDestroy()
    }

    /**
     * Medicine names are private: do not read them out when the phone is on
     * silent, in Do Not Disturb or in a call, or when the user has turned
     * these notifications off.
     */
    private fun reasonToStayQuiet(): String? {
        val notifications = getSystemService(NotificationManager::class.java)
        val audio = getSystemService(AudioManager::class.java)
        val blocked = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            notifications.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
        val filter = notifications.currentInterruptionFilter
        return when {
            !notifications.areNotificationsEnabled() || blocked -> "notifications are off"
            filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN -> "do not disturb"
            audio.ringerMode != AudioManager.RINGER_MODE_NORMAL -> "phone is on silent"
            audio.mode != AudioManager.MODE_NORMAL -> "in a call"
            else -> null
        }
    }

    companion object {
        private const val TAG = "VoiceReminder"
        private const val CHANNEL_ID = "voice_reminders"
        private const val NOTIFICATION_ID = 900_001 // dose notifications use 1..400
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_BODY = "body"
        private const val EXTRA_ENGLISH = "english"
        private const val EXTRA_BANGLA = "bangla"
        private const val EXTRA_DOSE_AT = "doseAt"
        private const val CHIME_MS = 3_000L
        private const val MAX_SPEAKING_MS = 180_000L

        private var wakeLock: PowerManager.WakeLock? = null

        fun start(context: Context, reminder: VoiceReminder) {
            // Keep the phone awake between the alarm and the end of the message.
            val lock = wakeLock ?: context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "mediremind:voice")
                .apply { setReferenceCounted(false) }
                .also { wakeLock = it }
            lock.acquire(MAX_SPEAKING_MS + 10_000L)

            // Time left, rounded up.
            val minutes = ((reminder.doseAt - System.currentTimeMillis() + 59_999) / 60_000).coerceAtLeast(1)
            val intent = Intent(context, VoiceReminderService::class.java)
                .putExtra(EXTRA_TITLE, reminder.title)
                .putExtra(EXTRA_BODY, reminder.body)
                .putExtra(EXTRA_ENGLISH, reminder.english.replace("{minutes}", englishMinutes(minutes)))
                .putExtra(EXTRA_BANGLA, reminder.bangla.replace("{minutes}", banglaMinutes(minutes)))
                .putExtra(EXTRA_DOSE_AT, reminder.doseAt)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: IllegalStateException) {
                // Not allowed to speak from the background ("Alarms & reminders" is off).
                Log.w(TAG, "cannot speak now, showing the notification only", e)
                context.getSystemService(NotificationManager::class.java).notify(
                    NOTIFICATION_ID,
                    buildNotification(context, reminder.title, reminder.body, reminder.doseAt),
                )
                releaseWakeLock()
            }
        }

        private fun releaseWakeLock() {
            wakeLock?.let { if (it.isHeld) it.release() }
        }

        private fun englishMinutes(n: Long) = if (n == 1L) "1 minute" else "$n minutes"

        private fun banglaMinutes(n: Long) =
            n.toString().map { '০' + (it - '0') }.joinToString("") + " মিনিট"

        private fun buildNotification(
            context: Context,
            title: String,
            body: String,
            doseAt: Long,
        ): Notification {
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Voice reminders",
                    NotificationManager.IMPORTANCE_HIGH,
                )
                channel.description = "Speaks 5 minutes before it is time to take a medicine"
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
                Notification.Builder(context, CHANNEL_ID)
                    // The dose's own notification takes over at that time.
                    .setTimeoutAfter((doseAt - System.currentTimeMillis()).coerceAtLeast(1_000))
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
                    .setPriority(Notification.PRIORITY_HIGH)
                    .setDefaults(Notification.DEFAULT_ALL)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return builder
                .setSmallIcon(R.drawable.ic_stat_medi)
                .setColor(0xFF0F766E.toInt())
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(VoiceReminders.openApp(context))
                .setAutoCancel(true)
                .build()
        }
    }
}
