package com.mikromanager.mikro_manager_pro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/**
 * Foreground service (dataSync) that keeps heavy MikroTik router syncs,
 * report aggregations, and bulk voucher generation/PDF jobs alive even
 * when the screen dims or the user switches apps.
 */
class MikroOperationService : Service() {

    companion object {
        const val CHANNEL_ID = "mikromanager_operations"
        const val NOTIFICATION_ID = 4101
        const val ACTION_START_OR_UPDATE = "com.mikromanager.pro.action.START_OR_UPDATE"
        const val ACTION_STOP = "com.mikromanager.pro.action.STOP"

        const val EXTRA_TITLE = "title"
        const val EXTRA_DETAIL = "detail"
        const val EXTRA_PROGRESS = "progress"
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                releaseWakeLock()
                stopForegroundCompat()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START_OR_UPDATE, null -> {
                val title = intent?.getStringExtra(EXTRA_TITLE) ?: "MikroManager Pro"
                val detail = intent?.getStringExtra(EXTRA_DETAIL) ?: "جاري تنفيذ العملية..."
                val progress = intent?.getIntExtra(EXTRA_PROGRESS, -1) ?: -1

                acquireWakeLock()
                val notification = buildNotification(title, detail, progress)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                    )
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "MikroManagerPro::OperationWakeLock"
            ).apply {
                setReferenceCounted(false)
                // 15-minute safety ceiling to guarantee no battery drain leak
                acquire(15 * 60 * 1000L)
            }
        } catch (_: Throwable) {
            // Non-fatal if device restricts wake locks
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {
        } finally {
            wakeLock = null
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "عمليات MikroManager Pro",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "تتبع تقدم مزامنة التقارير وتوليد وطباعة الكروت في الخلفية"
                    setShowBadge(false)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(title: String, detail: String, progress: Int): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = if (launchIntent != null) {
            PendingIntent.getActivity(
                this,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        } else {
            null
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(detail)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)

        if (pendingIntent != null) {
            builder.setContentIntent(pendingIntent)
        }

        if (progress in 0..100) {
            builder.setProgress(100, progress, false)
            builder.setSubText("$progress%")
        } else {
            builder.setProgress(0, 0, true)
        }

        return builder.build()
    }
}
