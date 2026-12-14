package com.hiro.yura

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import kotlin.math.sqrt

/**
 * Little phone moments Yura notices, like a roommate: the charger going in,
 * a low battery, earphones, the phone unlocked after a while, the screen going
 * off, a shake. Only the kind of moment goes to her (nothing else is read).
 */
object PhoneMoments {
    private var receiver: BroadcastReceiver? = null
    private var audioCb: AudioDeviceCallback? = null
    private var shake: SensorEventListener? = null
    private var send: ((String) -> Unit)? = null

    fun start(ctx: Context, onMoment: (String) -> Unit) {
        val app = ctx.applicationContext
        send = onMoment
        if (receiver != null) return // already listening (the newest callback is used)
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) {
                when (i.action) {
                    Intent.ACTION_POWER_CONNECTED -> send?.invoke("charging")
                    Intent.ACTION_BATTERY_LOW -> send?.invoke("battery_low")
                    Intent.ACTION_USER_PRESENT -> {
                        send?.invoke("unlock")
                        listenShake(app, true)
                    }
                    Intent.ACTION_SCREEN_ON -> listenShake(app, true)
                    Intent.ACTION_SCREEN_OFF -> {
                        send?.invoke("screen_off")
                        listenShake(app, false)
                    }
                }
            }
        }
        val f = IntentFilter().apply {
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_BATTERY_LOW)
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        try {
            if (android.os.Build.VERSION.SDK_INT >= 33) app.registerReceiver(r, f, Context.RECEIVER_NOT_EXPORTED) else app.registerReceiver(r, f)
            receiver = r
        } catch (_: Exception) {}
        // Earphones (wired or Bluetooth): the phone tells about the ones already
        // there right away, so only ones added after the first moment count.
        val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val since = System.currentTimeMillis()
        val cb = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) {
                if (System.currentTimeMillis() - since < 3000) return
                val ear = added.any {
                    it.isSink && it.type in setOf(
                        AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_USB_HEADSET
                    )
                }
                if (ear) send?.invoke("earphones")
            }
        }
        try {
            am.registerAudioDeviceCallback(cb, Handler(Looper.getMainLooper()))
            audioCb = cb
        } catch (_: Exception) {}
        listenShake(app, true)
    }

    /** A shake: two hard jolts close together (only while the screen is on). */
    private fun listenShake(app: Context, on: Boolean) {
        val sm = app.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        if (!on) {
            shake?.let { sm.unregisterListener(it) }
            shake = null
            return
        }
        if (shake != null) return
        val acc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        var lastJolt = 0L
        var lastShake = 0L
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                val g = sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2])
                if (g < 24f) return
                val now = System.currentTimeMillis()
                if (now - lastJolt in 80L..600L && now - lastShake > 4000L) {
                    lastShake = now
                    send?.invoke("shake")
                }
                lastJolt = now
            }
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sm.registerListener(l, acc, SensorManager.SENSOR_DELAY_UI)
        shake = l
    }
}
