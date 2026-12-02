package bd.edu.eastdelta.mediremind

import bd.edu.eastdelta.mediremind.voice.VoiceReminder
import bd.edu.eastdelta.mediremind.voice.VoiceReminders
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Dart side: lib/features/reminders/data/voice_reminder_scheduler.dart
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mediremind/voice_reminders")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "replaceAll" -> {
                        val plan = call.arguments<List<Map<String, Any>>>().orEmpty()
                        VoiceReminders.replaceAll(applicationContext, plan.map(VoiceReminder::fromMap))
                        result.success(null)
                    }
                    "isEnabled" -> result.success(VoiceReminders.isEnabled(applicationContext))
                    "setEnabled" -> {
                        VoiceReminders.setEnabled(applicationContext, call.arguments<Boolean>() == true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
