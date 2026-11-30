package com.wextechnology.wex_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // System share sheet for plain text (product links, order summaries, data export).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wex/share")
            .setMethodCallHandler { call, result ->
                if (call.method != "shareText") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val text = call.argument<String>("text") ?: ""
                val subject = call.argument<String>("subject")
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                    if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                try {
                    startActivity(Intent.createChooser(send, subject))
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
    }
}
