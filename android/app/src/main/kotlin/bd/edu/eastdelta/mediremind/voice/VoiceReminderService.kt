package bd.edu.eastdelta.mediremind.voice

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import bd.edu.eastdelta.mediremind.R
import java.util.Locale

/**
 * Shows a heads-up notification and reads it aloud with the phone's own
 * text-to-speech, so it also works offline and while the app is closed.
 */
class VoiceReminderService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { finish("timed out") }

    private var tts: TextToSpeech? = null
    private var ready = false
    private var focus: AudioFocusRequest? = null
    private var lastStartId = 0

    /** Waiting for the speech engine to start. */
    private val waiting = ArrayDeque<String>()

    /** Reminders not finished speaking yet. */
    private var unfinished = 0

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

        val speech = intent?.getStringExtra(EXTRA_SPEECH)
        val quietBecause = reasonToStayQuiet()
        if (speech == null || quietBecause != null) {
            if (unfinished == 0) finish(quietBecause ?: "nothing to say")
            return START_NOT_STICKY
        }

        unfinished++
        handler.removeCallbacks(giveUp)
        handler.postDelayed(giveUp, MAX_SPEAKING_MS)
        if (ready) {
            say(speech)
        } else {
            waiting.add(speech)
            if (tts == null) tts = TextToSpeech(this) { status -> handler.post { onEngineStarted(status) } }
        }
        return START_NOT_STICKY
    }

    private fun onEngineStarted(status: Int) {
        val engine = tts ?: return
        if (status != TextToSpeech.SUCCESS) {
            waiting.clear()
            finish("no speech engine")
            return
        }
        engine.setAudioAttributes(AUDIO)
        engine.setSpeechRate(0.9f) // a little slower, easier to follow
        // If English is missing, the engine's default voice is used instead.
        engine.setLanguage(Locale.US)
        engine.setOnUtteranceProgressListener(
            object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {
                    Log.i(TAG, "speaking")
                }

                override fun onDone(utteranceId: String?) = done("spoken")

                override fun onStop(utteranceId: String?, interrupted: Boolean) = done("stopped")

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) = done("speech failed")

                override fun onError(utteranceId: String?, errorCode: Int) = done("speech failed ($errorCode)")

                private fun done(result: String) {
                    handler.post { onSpoken(result) }
                }
            },
        )
        ready = true
        lowerOtherSounds()
        while (waiting.isNotEmpty()) say(waiting.removeAt(0))
    }

    private fun say(speech: String) {
        val engine = tts ?: return
        // Let the notification's chime finish first.
        engine.playSilentUtterance(CHIME_MS, TextToSpeech.QUEUE_ADD, null)
        val queued = engine.speak(speech, TextToSpeech.QUEUE_ADD, null, "dose-$lastStartId")
        if (queued != TextToSpeech.SUCCESS) handler.post { onSpoken("could not queue speech") }
    }

    private fun onSpoken(result: String) {
        unfinished--
        if (unfinished <= 0) finish(result)
    }

    /** Stops the service but leaves the notification for the user to read. */
    private fun finish(reason: String) {
        Log.i(TAG, "finished: $reason")
        unfinished = 0
        handler.removeCallbacks(giveUp)
        restoreOtherSounds()
        stopForeground(STOP_FOREGROUND_DETACH)
        stopSelf(lastStartId)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        restoreOtherSounds()
        tts?.shutdown()
        tts = null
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

    private fun lowerOtherSounds() {
        val audio = getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(AUDIO)
                .build()
                .also { audio.requestAudioFocus(it) }
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        }
    }

    private fun restoreOtherSounds() {
        val audio = getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus?.let { audio.abandonAudioFocusRequest(it) }
            focus = null
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
    }

    companion object {
        private const val TAG = "VoiceReminder"
        private const val CHANNEL_ID = "voice_reminders"
        private const val NOTIFICATION_ID = 900_001 // dose notifications use 1..400
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_BODY = "body"
        private const val EXTRA_SPEECH = "speech"
        private const val EXTRA_DOSE_AT = "doseAt"
        private const val CHIME_MS = 3_000L
        private const val MAX_SPEAKING_MS = 90_000L

        /** The alarm volume: media volume is often turned right down. */
        private val AUDIO: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()

        private var wakeLock: PowerManager.WakeLock? = null

        fun start(context: Context, reminder: VoiceReminder) {
            // Keep the phone awake between the alarm and the end of the message.
            val lock = wakeLock ?: context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "mediremind:voice")
                .apply { setReferenceCounted(false) }
                .also { wakeLock = it }
            lock.acquire(MAX_SPEAKING_MS + 10_000L)

            val intent = Intent(context, VoiceReminderService::class.java)
                .putExtra(EXTRA_TITLE, reminder.title)
                .putExtra(EXTRA_BODY, reminder.body)
                .putExtra(EXTRA_SPEECH, reminder.speech.replace("{minutes}", timeLeft(reminder.doseAt)))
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

        /** "5 minutes", rounded up. */
        private fun timeLeft(doseAt: Long): String {
            val left = doseAt - System.currentTimeMillis()
            val minutes = ((left + 59_999) / 60_000).coerceAtLeast(1)
            return if (minutes == 1L) "1 minute" else "$minutes minutes"
        }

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
