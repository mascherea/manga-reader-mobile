package com.mascherea.manga_reader_mobile

import android.media.MediaScannerConnection
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.mascherea.manga_reader_mobile/media"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanPaths" -> {
                        val paths = call.argument<List<String>>("paths")
                        if (!paths.isNullOrEmpty()) {
                            MediaScannerConnection.scanFile(
                                applicationContext,
                                paths.toTypedArray(),
                                null,
                                null
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
