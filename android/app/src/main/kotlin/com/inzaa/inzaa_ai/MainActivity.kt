package com.inzaa.inzaa_ai

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {
    private val channelName = "com.inzaa.ai/platform"
    private val notifChannelId = "inzaa_render_status"
    private var wakeLock: PowerManager.WakeLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureNotificationChannel()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveVideoToGallery" -> {
                        val path = call.argument<String>("path")
                        val displayName = call.argument<String>("displayName") ?: "inzaa_video.mp4"
                        if (path.isNullOrBlank()) {
                            result.error("ARG_ERROR", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val savedUri = saveToMediaStore(File(path), displayName)
                            result.success(savedUri)
                        } catch (e: Exception) {
                            result.error("MEDIASTORE_ERROR", e.message, null)
                        }
                    }

                    "showCompletionNotification" -> {
                        val title = call.argument<String>("title") ?: "INZAA AI"
                        val body = call.argument<String>("body") ?: "Video saved to Gallery"
                        postNotification(title, body)
                        result.success(true)
                    }

                    "setWakeLock" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        toggleWakeLock(enabled)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun saveToMediaStore(sourceFile: File, displayName: String): String {
        if (!sourceFile.exists()) {
            throw IllegalStateException("Rendered file does not exist: ${sourceFile.absolutePath}")
        }
        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/INZAA_AI")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }

        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }

        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("MediaStore insert returned null")

        resolver.openOutputStream(uri)?.use { out ->
            FileInputStream(sourceFile).use { input ->
                input.copyTo(out, bufferSize = 64 * 1024)
            }
        } ?: throw IllegalStateException("Unable to open MediaStore output stream")

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val publish = ContentValues().apply {
                put(MediaStore.Video.Media.IS_PENDING, 0)
            }
            resolver.update(uri, publish, null, null)
        }

        return uri.toString()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                notifChannelId,
                "INZAA AI Video Exports",
                NotificationManager.IMPORTANCE_DEFAULT
            )
            mgr.createNotificationChannel(channel)
        }
    }

    private fun postNotification(title: String, body: String) {
        val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, notifChannelId)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .build()
        mgr.notify(1042, notification)
    }

    private fun toggleWakeLock(enabled: Boolean) {
        if (enabled) {
            if (wakeLock == null) {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "inzaa_ai:pipeline")
            }
            if (wakeLock?.isHeld == false) {
                wakeLock?.acquire(45 * 60 * 1000L)
            }
        } else {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        }
    }

    override fun onDestroy() {
        toggleWakeLock(false)
        super.onDestroy()
    }
}
