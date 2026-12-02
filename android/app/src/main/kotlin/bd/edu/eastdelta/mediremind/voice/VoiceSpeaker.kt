package bd.edu.eastdelta.mediremind.voice

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Log
import java.util.Locale

/** The language(s) Medi speaks. Codes match VoiceLanguage in voice_message.dart. */
enum class VoiceLanguage(val code: String) {
    ENGLISH("en"),
    BANGLA("bn"),
    BOTH("both"),
    ;

    /** What to say, in order. Bangla alone falls back to English if the phone has no Bangla voice. */
    fun lines(english: String, bangla: String): List<SpokenLine> = when {
        this == ENGLISH || bangla.isEmpty() -> listOf(SpokenLine(english, SpokenLine.ENGLISH))
        this == BANGLA -> listOf(SpokenLine(bangla, SpokenLine.BANGLA, fallback = english))
        else -> listOf(SpokenLine(bangla, SpokenLine.BANGLA), SpokenLine(english, SpokenLine.ENGLISH))
    }

    companion object {
        /** Bangla on a phone set to Bangla, English otherwise. */
        val default get() = if (Locale.getDefault().language == "bn") BANGLA else ENGLISH

        fun of(code: String?) = entries.firstOrNull { it.code == code } ?: default
    }
}

/** A sentence, the locales that can read it (best first), and an English stand-in. */
class SpokenLine(val text: String, val locales: List<Locale>, val fallback: String? = null) {
    companion object {
        val ENGLISH = listOf("en-US", "en-GB", "en").map(Locale::forLanguageTag)
        val BANGLA = listOf("bn-BD", "bn-IN", "bn").map(Locale::forLanguageTag)
    }
}

/**
 * Reads lines aloud, one after another, with the phone's text-to-speech.
 * Use from the main thread; [onIdle] is called there when everything is said.
 */
class VoiceSpeaker(context: Context, private val onIdle: (Outcome) -> Unit) {
    /** Result names match VoiceOutcome in voice_reminder_scheduler.dart. */
    enum class Outcome { SPOKEN, LANGUAGE_MISSING, FAILED }

    private val context = context.applicationContext
    private val handler = Handler(Looper.getMainLooper())
    private val audio = this.context.getSystemService(AudioManager::class.java)

    private var tts: TextToSpeech? = null
    private var ready = false
    private var focus: AudioFocusRequest? = null

    /** Waiting for the speech engine to start. */
    private val waiting = mutableListOf<Pair<List<SpokenLine>, Long>>()

    /** Handed to the engine and not finished yet, by utterance id. */
    private val speaking = mutableMapOf<String, SpokenLine>()
    private var nextId = 0
    private var outcome = Outcome.SPOKEN

    val isBusy get() = waiting.isNotEmpty() || speaking.isNotEmpty()

    /** Adds [lines] to what is being said, after [pauseMs] of silence. */
    fun speak(lines: List<SpokenLine>, pauseMs: Long = 0) {
        if (ready) {
            enqueue(lines, pauseMs)
            return
        }
        waiting.add(lines to pauseMs)
        if (tts == null) tts = TextToSpeech(context) { status -> handler.post { onEngineStarted(status) } }
    }

    fun shutdown() {
        handler.removeCallbacksAndMessages(null)
        waiting.clear()
        speaking.clear()
        restoreOtherSounds()
        tts?.shutdown()
        tts = null
        ready = false
    }

    private fun onEngineStarted(status: Int) {
        val engine = tts ?: return
        if (status != TextToSpeech.SUCCESS) {
            waiting.clear()
            outcome = Outcome.FAILED
            idle()
            return
        }
        engine.setAudioAttributes(AUDIO)
        engine.setSpeechRate(0.9f) // a little slower, easier to follow
        engine.setOnUtteranceProgressListener(
            object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {
                    Log.i(TAG, "speaking $utteranceId")
                }

                override fun onDone(utteranceId: String?) {
                    handler.post { onLineEnded(utteranceId, failed = false) }
                }

                override fun onStop(utteranceId: String?, interrupted: Boolean) {
                    handler.post { onLineEnded(utteranceId, failed = false) }
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    handler.post { onLineEnded(utteranceId, failed = true) }
                }

                override fun onError(utteranceId: String?, errorCode: Int) {
                    Log.w(TAG, "$utteranceId failed: $errorCode")
                    handler.post { onLineEnded(utteranceId, failed = true) }
                }
            },
        )
        ready = true
        val queued = waiting.toList()
        waiting.clear()
        queued.forEach { (lines, pauseMs) -> enqueue(lines, pauseMs) }
    }

    private fun enqueue(lines: List<SpokenLine>, pauseMs: Long) {
        if (!isBusy) lowerOtherSounds()
        if (pauseMs > 0) tts?.playSilentUtterance(pauseMs, TextToSpeech.QUEUE_ADD, null)
        lines.forEach { say(it) }
        if (!isBusy) idle()
    }

    private fun say(line: SpokenLine) {
        val engine = tts ?: return
        if (!useLanguage(engine, line)) {
            Log.w(TAG, "no voice for ${line.locales.first()}")
            sayFallback(line)
            return
        }
        val id = "${line.locales.first().language}-${nextId++}"
        speaking[id] = line
        if (engine.speak(line.text, TextToSpeech.QUEUE_ADD, null, id) != TextToSpeech.SUCCESS) {
            speaking.remove(id)
            sayFallback(line)
        }
    }

    private fun sayFallback(line: SpokenLine) {
        if (line.locales === SpokenLine.BANGLA) outcome = Outcome.LANGUAGE_MISSING
        else outcome = Outcome.FAILED
        line.fallback?.let { say(SpokenLine(it, SpokenLine.ENGLISH)) }
    }

    /** Picks a voice for [line]; the choice applies to the next speak() call only. */
    private fun useLanguage(engine: TextToSpeech, line: SpokenLine): Boolean {
        val found = line.locales.any { locale ->
            engine.setLanguage(locale) >= TextToSpeech.LANG_AVAILABLE && isInstalled(engine.voice)
        }
        // Without an English voice, the engine's own default is the best we can do.
        return found || line.locales === SpokenLine.ENGLISH
    }

    /** Some engines report a language as available before its voice has been downloaded. */
    private fun isInstalled(voice: Voice?): Boolean =
        voice?.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true

    private fun onLineEnded(utteranceId: String?, failed: Boolean) {
        val line = speaking.remove(utteranceId) ?: return
        if (failed) sayFallback(line)
        if (!isBusy) idle()
    }

    private fun idle() {
        val result = outcome
        outcome = Outcome.SPOKEN
        restoreOtherSounds()
        onIdle(result)
    }

    private fun lowerOtherSounds() {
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
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus?.let { audio.abandonAudioFocusRequest(it) }
            focus = null
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
    }

    private companion object {
        const val TAG = "VoiceReminder"

        /** The alarm volume: media volume is often turned right down. */
        val AUDIO: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
    }
}
