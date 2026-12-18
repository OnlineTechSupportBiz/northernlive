// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

package biz.onlinetechsupport.northernlive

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
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the process (and therefore the RootEncoder pipeline) alive while live.
 * The persistent notification exposes a Stop action and opens the app on tap.
 */
class StreamService : Service() {
    companion object {
        const val CHANNEL_ID = "northernlive_live"
        const val NOTIFICATION_ID = 4201
        const val ACTION_START = "biz.onlinetechsupport.northernlive.START_STREAM"
        const val ACTION_STOP = "biz.onlinetechsupport.northernlive.STOP_STREAM"

        @Volatile
        private var isForeground = false

        fun start(context: Context, screen: Boolean) {
            val intent = Intent(context, StreamService::class.java).apply {
                action = ACTION_START
                putExtra("screen", screen)
            }
            isForeground = true
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            if (!isForeground) return
            isForeground = false
            context.stopService(Intent(context, StreamService::class.java))
        }

        fun updateNotification(context: Context?, state: String, destination: String) {
            val ctx = context ?: return
            if (!isForeground) return
            runCatching {
                val manager = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(NOTIFICATION_ID, buildNotification(ctx, state, destination))
            }
        }

        private fun buildNotification(context: Context, state: String, destination: String): Notification {
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = PendingIntent.getActivity(
                context, 0, openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val stopIntent = Intent(context, StreamService::class.java).apply { action = ACTION_STOP }
            val stopPending = PendingIntent.getService(
                context, 1, stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val status = when (state) {
                "connected" -> "Live on $destination"
                "reconnecting" -> "Reconnecting to $destination"
                "failed" -> "Connection failed on $destination"
                "disconnected" -> "Disconnected from $destination"
                else -> "Connecting to $destination"
            }
            return NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_live)
                .setContentTitle("NorthernLive is live")
                .setContentText(status)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(NotificationCompat.CATEGORY_SERVICE)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setContentIntent(openPending)
                .addAction(0, "Stop", stopPending)
                .build()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "Live broadcast", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shown while NorthernLive is streaming"
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                isForeground = false
                NativeEngine.stopFromNotification(applicationContext)
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                isForeground = true
                val screen = intent?.getBooleanExtra("screen", false) ?: false
                val notification = buildNotification(applicationContext, "connecting", "destination")
                val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA or
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                        (if (screen) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else 0)
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && screen) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
                } else {
                    0
                }
                ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, type)
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        isForeground = false
        super.onDestroy()
    }
}
