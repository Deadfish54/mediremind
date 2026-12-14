package bd.edu.eastdelta.mediremind

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * "Scan a medicine": reads printed text from a photo with on-device ML Kit.
 * Mirrors MedicineTextReader in ios/Runner/AppDelegate.swift (Apple Vision);
 * both answer on "mediremind/ocr" for lib/features/scan/data/text_scanner.dart.
 */
class OcrChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "mediremind/ocr")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "readLines") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            if (path == null) {
                result.error("bad_args", "Missing image path", null)
                return@setMethodCallHandler
            }
            val image = try {
                InputImage.fromFilePath(context, Uri.fromFile(File(path)))
            } catch (e: Exception) {
                result.error("bad_image", e.message, null)
                return@setMethodCallHandler
            }
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            recognizer.process(image)
                .addOnSuccessListener { text ->
                    val lines = text.textBlocks.flatMap { block ->
                        block.lines.map { line ->
                            mapOf(
                                "text" to line.text,
                                "height" to (line.boundingBox?.height() ?: 0).toDouble(),
                            )
                        }
                    }
                    result.success(lines)
                }
                .addOnFailureListener { e -> result.error("ocr_failed", e.message, null) }
                .addOnCompleteListener { recognizer.close() }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)
}
