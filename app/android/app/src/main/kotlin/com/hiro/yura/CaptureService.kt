package com.hiro.yura

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.io.ByteArrayOutputStream

/**
 * "Watch with me": keeps a small, low-resolution view of the screen while Hiro
 * has it switched on. A picture is taken only when Yura asks for one.
 * Android shows its own "sharing your screen" icon the whole time.
 */
class CaptureService : Service() {
    companion object {
        @Volatile var active = false
        private var projection: MediaProjection? = null
        private var vDisplay: VirtualDisplay? = null
        private var reader: ImageReader? = null
        private var w = 0
        private var h = 0

        fun grab(targetWidth: Int): ByteArray? {
            val r = reader ?: return null
            val image = try { r.acquireLatestImage() } catch (e: Exception) { null } ?: return null
            try {
                val plane = image.planes[0]
                val rowPadding = plane.rowStride - plane.pixelStride * w
                val full = Bitmap.createBitmap(w + rowPadding / plane.pixelStride, h, Bitmap.Config.ARGB_8888)
                full.copyPixelsFromBuffer(plane.buffer)
                val cropped = Bitmap.createBitmap(full, 0, 0, w, h)
                val scale = targetWidth.toFloat() / w
                val small = Bitmap.createScaledBitmap(cropped, targetWidth, (h * scale).toInt(), true)
                val out = ByteArrayOutputStream()
                small.compress(Bitmap.CompressFormat.JPEG, 70, out)
                return out.toByteArray()
            } finally {
                image.close()
            }
        }

        fun release() {
            active = false
            try { vDisplay?.release() } catch (_: Exception) {}
            try { reader?.close() } catch (_: Exception) {}
            try { projection?.stop() } catch (_: Exception) {}
            vDisplay = null; reader = null; projection = null
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val channel = "yura_watch"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(NotificationChannel(channel, "Watch with me", NotificationManager.IMPORTANCE_LOW))
        }
        val notification: Notification = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, channel) else @Suppress("DEPRECATION") Notification.Builder(this))
            .setContentTitle("Yura is watching with you 👀")
            .setContentText("Turn it off in Yura anytime.")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(7711, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(7711, notification)
        }

        val code = intent?.getIntExtra("resultCode", 0) ?: 0
        @Suppress("DEPRECATION")
        val data: Intent? = if (Build.VERSION.SDK_INT >= 33) intent?.getParcelableExtra("data", Intent::class.java) else intent?.getParcelableExtra("data")
        if (data == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val p = mpm.getMediaProjection(code, data) ?: run { stopSelf(); return START_NOT_STICKY }
        p.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                release()
                stopSelf()
            }
        }, Handler(Looper.getMainLooper()))

        val metrics = resources.displayMetrics
        // A small copy of the screen is enough for Yura to understand it (and kind to the battery).
        w = 540
        h = (metrics.heightPixels.toFloat() / metrics.widthPixels * w).toInt()
        val r = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 2)
        vDisplay = p.createVirtualDisplay("yura-watch", w, h, metrics.densityDpi / 2,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, r.surface, null, null)
        reader = r
        projection = p
        active = true
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        release()
        super.onDestroy()
    }
}
