package bd.edu.eastdelta.mediremind

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Answers lib/features/reports/data/report_sharer.dart: opens the share sheet. */
class ShareChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "mediremind/share")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "shareText") return@setMethodCallHandler result.notImplemented()
            val send = Intent(Intent.ACTION_SEND)
                .setType("text/plain")
                .putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject"))
                .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
            try {
                activity.startActivity(Intent.createChooser(send, "Share report"))
                result.success(true)
            } catch (e: ActivityNotFoundException) {
                result.success(false)
            }
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)
}
