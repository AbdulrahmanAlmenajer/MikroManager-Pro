package com.mikromanager.mikro_manager_pro

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Uses FlutterFragmentActivity so local_auth BiometricPrompt works natively on Android,
 * and bridges MikroOperationService via MethodChannel for resilient background operations.
 */
class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val OPERATION_CHANNEL = "com.mikromanager.pro/operation_service"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OPERATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startOperation", "updateProgress" -> {
                        val title = call.argument<String>("title") ?: "MikroManager Pro"
                        val detail = call.argument<String>("detail") ?: "جاري تنفيذ العملية..."
                        val progress = call.argument<Int>("progress") ?: -1
                        startOrUpdateService(title, detail, progress)
                        result.success(true)
                    }
                    "stopOperation" -> {
                        stopOperationService()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startOrUpdateService(title: String, detail: String, progress: Int) {
        try {
            val intent = Intent(this, MikroOperationService::class.java).apply {
                action = MikroOperationService.ACTION_START_OR_UPDATE
                putExtra(MikroOperationService.EXTRA_TITLE, title)
                putExtra(MikroOperationService.EXTRA_DETAIL, detail)
                putExtra(MikroOperationService.EXTRA_PROGRESS, progress)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (_: Throwable) {
            // Gracefully ignore if OS restricts foreground start while app is backgrounded
        }
    }

    private fun stopOperationService() {
        try {
            val intent = Intent(this, MikroOperationService::class.java).apply {
                action = MikroOperationService.ACTION_STOP
            }
            startService(intent)
        } catch (_: Throwable) {
            try {
                stopService(Intent(this, MikroOperationService::class.java))
            } catch (_: Throwable) {
            }
        }
    }
}
