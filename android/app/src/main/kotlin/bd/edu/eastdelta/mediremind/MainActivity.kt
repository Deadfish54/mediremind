package bd.edu.eastdelta.mediremind

import bd.edu.eastdelta.mediremind.voice.VoiceReminderChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var voice: VoiceReminderChannel? = null
    private var share: ShareChannel? = null
    private var ocr: OcrChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice = VoiceReminderChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        share = ShareChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        ocr = OcrChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.dispose()
        voice = null
        share?.dispose()
        share = null
        ocr?.dispose()
        ocr = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
