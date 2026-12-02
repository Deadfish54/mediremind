package bd.edu.eastdelta.mediremind.voice

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Answers lib/features/reminders/data/voice_reminder_scheduler.dart. */
class VoiceReminderChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "mediremind/voice_reminders")
    private val context = activity.applicationContext
    private var sample: VoiceSpeaker? = null
    private var sampleResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "replaceAll" -> {
                val plan = call.arguments<List<Map<String, Any>>>().orEmpty()
                VoiceReminders.replaceAll(context, plan.map(VoiceReminder::fromMap))
                result.success(null)
            }
            "settings" -> result.success(
                mapOf(
                    "enabled" to VoiceReminders.isEnabled(context),
                    "language" to VoiceReminders.language(context).code,
                ),
            )
            "setEnabled" -> {
                VoiceReminders.setEnabled(context, call.arguments<Boolean>() == true)
                result.success(null)
            }
            "setLanguage" -> {
                VoiceReminders.setLanguage(context, VoiceLanguage.of(call.arguments()))
                result.success(null)
            }
            "playSample" -> playSample(
                VoiceLanguage.of(call.argument("language")),
                call.argument<String>("english").orEmpty(),
                call.argument<String>("bangla").orEmpty(),
                result,
            )
            "installVoices" -> result.success(openVoiceInstaller())
            else -> result.notImplemented()
        }
    }

    /** Speaks at once, whatever the ringer says: the user has just asked to hear it. */
    private fun playSample(
        language: VoiceLanguage,
        english: String,
        bangla: String,
        result: MethodChannel.Result,
    ) {
        stopSample()
        sampleResult = result
        sample = VoiceSpeaker(context) { outcome -> stopSample(outcome.name) }
            .apply { speak(language.lines(english, bangla)) }
    }

    private fun stopSample(outcome: String? = null) {
        sample?.shutdown()
        sample = null
        sampleResult?.success(outcome)
        sampleResult = null
    }

    /** Opens the speech engine's voice downloads, or else the system's speech settings. */
    private fun openVoiceInstaller(): Boolean = listOf(
        Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA),
        Intent("com.android.settings.TTS_SETTINGS"),
        Intent(Settings.ACTION_SETTINGS),
    ).any {
        try {
            // Its own task, so reopening MediRemind does not land on that page.
            activity.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    fun dispose() {
        stopSample()
        channel.setMethodCallHandler(null)
    }
}
