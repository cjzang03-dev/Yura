package com.hiro.yura

import android.app.ActivityManager
import android.app.AppOpsManager
import android.content.ComponentName
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.app.KeyguardManager
import android.view.WindowManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.Uri
import android.os.BatteryManager
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.view.KeyEvent
import android.provider.MediaStore
import android.app.SearchManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Yura's small native helpers:
 *  - which app is on screen (needs "Usage access", which Hiro turns on himself)
 *  - "Watch with me": a quick look at the screen, only after Hiro allows it each time.
 */
class MainActivity : FlutterActivity() {
    private val captureRequest = 4721
    private var pendingCapture: MethodChannel.Result? = null
    // Opened by the phone restarting (BootReceiver), not by Hiro.
    private var startedAtBoot = false

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        startedAtBoot = intent?.getBooleanExtra("boot", false) ?: false
        super.onCreate(savedInstanceState)
    }

    /** Runs a touch-helper job on its own thread; the answer comes back on the main one. */
    private fun touch(result: MethodChannel.Result, fallback: Any?, job: (YuraTouchService) -> Any?) {
        val t = YuraTouchService.instance ?: return result.success(fallback)
        YuraTouchService.worker.execute {
            val r = try { job(t) } catch (e: Exception) { fallback }
            runOnUiThread { try { result.success(r) } catch (_: Exception) {} }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yura/device")
        // New chat messages go to Yura while she's running (she tells Hiro who wrote).
        YuraNotifyService.onNew = { m -> runOnUiThread { try { channel.invokeMethod("message", m) } catch (e: Exception) {} } }
        // Phone moments she notices (charger, earphones, unlock, shake…).
        PhoneMoments.start(this) { kind -> runOnUiThread { try { channel.invokeMethod("moment", kind) } catch (e: Exception) {} } }
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "hasUsageAccess" -> result.success(hasUsageAccess())
                    "startedAtBoot" -> {
                        result.success(startedAtBoot)
                        startedAtBoot = false
                    }
                    "toBack" -> {
                        moveTaskToBack(true)
                        result.success(true)
                    }
                    "openUsageAccess" -> {
                        startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "openPermission" -> {
                        // The phone's own page for one of Yura's permissions, so Hiro can turn it off there too.
                        val pkg = Uri.parse("package:$packageName")
                        val i = when (call.argument<String>("kind")) {
                            "overlay" -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, pkg)
                            "usage" -> Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                            "touch" -> Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                            "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            "battery" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg) // location, microphone, camera…
                        }
                        try {
                            startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        } catch (e: Exception) {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        result.success(true)
                    }
                    "foregroundApp" -> result.success(foregroundApp())
                    "homeApp" -> result.success(homeApp())
                    "startCapture" -> startCapture(result)
                    "grab" -> result.success(CaptureService.grab(call.argument<Int>("width") ?: 540))
                    "stopCapture" -> {
                        stopService(Intent(this, CaptureService::class.java))
                        CaptureService.release()
                        result.success(true)
                    }
                    "capturing" -> result.success(CaptureService.active)
                    "battery" -> {
                        val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                        result.success(mapOf("level" to bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY), "charging" to bm.isCharging))
                    }
                    "torch" -> {
                        val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
                        val id = cm.cameraIdList.firstOrNull { cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true }
                        if (id == null) result.success(false) else {
                            cm.setTorchMode(id, call.argument<Boolean>("on") ?: true)
                            result.success(true)
                        }
                    }
                    "volume" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val s = AudioManager.STREAM_MUSIC
                        when (call.argument<String>("action")) {
                            "up" -> am.adjustStreamVolume(s, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI)
                            "down" -> am.adjustStreamVolume(s, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI)
                            "mute" -> am.adjustStreamVolume(s, AudioManager.ADJUST_MUTE, AudioManager.FLAG_SHOW_UI)
                            "unmute" -> am.adjustStreamVolume(s, AudioManager.ADJUST_UNMUTE, AudioManager.FLAG_SHOW_UI)
                            "max" -> am.setStreamVolume(s, am.getStreamMaxVolume(s), AudioManager.FLAG_SHOW_UI)
                            "half" -> am.setStreamVolume(s, am.getStreamMaxVolume(s) / 2, AudioManager.FLAG_SHOW_UI)
                        }
                        result.success(true)
                    }
                    "duck" -> {
                        duck(call.argument<Boolean>("on") ?: false)
                        result.success(true)
                    }
                    "touchReady" -> result.success(YuraTouchService.instance != null)
                    // Wi-Fi / mobile data on or off, when Hiro asks.
                    "network" -> {
                        val what = call.argument<String>("what") ?: "wifi"
                        val on = call.argument<Boolean>("on") ?: true
                        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as android.net.wifi.WifiManager
                        val isOn: () -> Boolean? = {
                            if (what == "wifi") wifi.isWifiEnabled
                            else try {
                                when (Settings.Global.getInt(contentResolver, "mobile_data", -1)) { 1 -> true; 0 -> false; else -> null }
                            } catch (_: Exception) { null }
                        }
                        if (isOn() == on) {
                            result.success("already")
                        } else if (what == "wifi" && android.os.Build.VERSION.SDK_INT < 29 && try {
                                @Suppress("DEPRECATION") wifi.setWifiEnabled(on)
                            } catch (_: Exception) { false }) {
                            result.success("done") // older Android: switched directly
                        } else {
                            val t = YuraTouchService.instance
                            if (t == null) result.success("touch")
                            else t.flipTile(what, on, isOn) { r -> runOnUiThread { result.success(r) } }
                        }
                    }
                    // Lock-screen Yura (only when Hiro turned it on in Settings).
                    "isLocked" -> result.success((getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked)
                    "showOverLock" -> {
                        overLock(true)
                        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
                        result.success(true)
                    }
                    "leaveLock" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        val stillLocked = km.isKeyguardLocked
                        overLock(false)
                        if (stillLocked) moveTaskToBack(true) // back to the lock screen
                        result.success(true)
                    }
                    "askUnlock" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        if (!km.isKeyguardLocked) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            km.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                                override fun onDismissSucceeded() { result.success(true) }
                                override fun onDismissCancelled() { result.success(false) }
                                override fun onDismissError() { result.success(false) }
                            })
                        } else {
                            result.success(false)
                        }
                    }
                    "messagesReady" -> {
                        val on = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: ""
                        result.success(on.contains(packageName))
                    }
                    "openMessageAccess" -> {
                        startActivity(Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "messages" -> result.success(YuraNotifyService.list())
                    "replyMessage" -> result.success(
                        YuraNotifyService.instance?.reply(call.argument<Int>("id") ?: -1, call.argument<String>("text") ?: "") ?: false
                    )
                    // Looking through the screen can take a while in big apps
                    // (Instagram): done off the main thread, so Yura never freezes.
                    "typeText" -> touch(result, false) { it.typeText(call.argument<String>("text") ?: "") }
                    "boxText" -> touch(result, null) { it.boxText() }
                    "tapSend" -> touch(result, false) { it.tapSend() }
                    "screenApp" -> touch(result, "") { it.screenApp() }
                    "openTouchSettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "tapLabel" -> touch(result, "") { it.tapLabel(call.argument<String>("label") ?: "") }
                    "screenText" -> touch(result, "") { it.screenText() }
                    "labelSpot" -> touch(result, null) { it.labelSpot(call.argument<String>("label") ?: "") }
                    "boxSpot" -> touch(result, null) { it.boxSpot() }
                    "screenLabels" -> touch(result, listOf<String>()) { it.screenLabels() }
                    "gesture" -> result.success(YuraTouchService.instance?.gesture(call.argument<String>("kind") ?: "") ?: false)
                    "playMusic" -> {
                        // Asks a music app to search and start playing (Spotify, YouTube Music… support this).
                        val q = call.argument<String>("query") ?: ""
                        val want = call.argument<String>("pkg") ?: ""
                        val pkgs = (if (want.isNotEmpty()) listOf(want) else listOf<String>()) +
                            listOf("com.spotify.music", "com.google.android.apps.youtube.music", "")
                        var played = ""
                        for (p in pkgs.distinct()) {
                            try {
                                val i = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
                                    .putExtra(SearchManager.QUERY, q)
                                    .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                if (p.isNotEmpty()) i.setPackage(p)
                                startActivity(i)
                                played = if (p.isEmpty()) "music" else p
                                break
                            } catch (e: Exception) {}
                        }
                        result.success(played)
                    }
                    "findSongs" -> {
                        // Songs saved on the phone (title/artist/album match). Nothing leaves the phone.
                        val q = (call.argument<String>("query") ?: "").trim()
                        val out = ArrayList<Map<String, Any>>()
                        @Suppress("DEPRECATION")
                        val proj = arrayOf(MediaStore.Audio.Media._ID, MediaStore.Audio.Media.TITLE, MediaStore.Audio.Media.ARTIST, MediaStore.Audio.Media.DATA)
                        // Songs the phone marks as music, and any other sound longer than a minute
                        // (downloaded or copied songs are often not marked).
                        var sel = "(${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.DURATION} > 60000)"
                        var args: Array<String>? = null
                        if (q.isNotEmpty()) {
                            sel += " AND (${MediaStore.Audio.Media.TITLE} LIKE ? OR ${MediaStore.Audio.Media.ARTIST} LIKE ? OR ${MediaStore.Audio.Media.ALBUM} LIKE ?)"
                            args = arrayOf("%$q%", "%$q%", "%$q%")
                        }
                        try {
                            contentResolver.query(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, proj, sel, args, null)?.use { c ->
                                while (c.moveToNext() && out.size < 4000) {
                                    out.add(mapOf("id" to c.getLong(0), "title" to (c.getString(1) ?: ""), "artist" to (c.getString(2) ?: ""), "path" to (c.getString(3) ?: "")))
                                }
                            }
                        } catch (e: Exception) {}
                        result.success(out)
                    }
                    "playSong" -> {
                        // Opens the phone's own music player with that song.
                        val id = (call.argument<Number>("id") ?: 0).toLong()
                        val uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "audio/*")
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION))
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "quietBeep" -> {
                        // The phone's speech engine beeps each time listening starts. While Yura
                        // waits for her name, silence that beep: mute the system and notification
                        // sounds (and media, only when nothing is playing) for a moment.
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val ms = (call.argument<Number>("ms") ?: 900).toLong()
                        val streams = mutableListOf(AudioManager.STREAM_SYSTEM, AudioManager.STREAM_NOTIFICATION)
                        if (!am.isMusicActive) streams.add(AudioManager.STREAM_MUSIC)
                        val muted = mutableListOf<Int>()
                        for (st in streams) {
                            try {
                                if (!am.isStreamMute(st)) {
                                    am.adjustStreamVolume(st, AudioManager.ADJUST_MUTE, 0)
                                    muted.add(st)
                                }
                            } catch (e: Exception) {}
                        }
                        android.os.Handler(mainLooper).postDelayed({
                            for (st in muted) {
                                try { am.adjustStreamVolume(st, AudioManager.ADJUST_UNMUTE, 0) } catch (e: Exception) {}
                            }
                        }, ms)
                        result.success(true)
                    }
                    "mediaKey" -> {
                        // pause, play, next, previous: works with whatever is playing.
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val code = when (call.argument<String>("kind")) {
                            "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE
                            "play" -> KeyEvent.KEYCODE_MEDIA_PLAY
                            "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
                            "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
                            else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                        }
                        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
                        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
                        result.success(true)
                    }
                    // Quietly closes an app that's in the background (Android lets apps do
                    // this before Android 14). Never Yura herself.
                    "call" -> {
                        // Only after Hiro said yes. With the phone permission it rings
                        // straight away; without it, the dialer opens with the number.
                        val num = call.argument<String>("number") ?: ""
                        if (num.isEmpty()) result.success(false) else {
                            val can = checkSelfPermission(android.Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED
                            startActivity(Intent(if (can) Intent.ACTION_CALL else Intent.ACTION_DIAL, Uri.parse("tel:$num")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(can)
                        }
                    }
                    "closeApp" -> {
                        val pkg = call.argument<String>("pkg") ?: ""
                        if (pkg.isEmpty() || pkg == packageName) result.success(false) else {
                            val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                            am.killBackgroundProcesses(pkg)
                            result.success(true)
                        }
                    }
                    "recentApps" -> result.success(recentApps(call.argument<Int>("hours") ?: 3))
                    "playingApps" -> result.success(playingApps())
                    "globalAction" -> result.success(YuraTouchService.instance?.global(call.argument<String>("kind") ?: "") ?: false)
                    "musicPlaying" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        result.success(am.isMusicActive)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("yura", e.message, null)
            }
        }
    }

    /** Keeps the screen on while Yura is over the lock screen (or stops).
     *  (She can show over it at all because of showWhenLocked in the manifest,
     *  which alarms use too; the app shows only her, never chats, while locked.) */
    private fun overLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // While Yura listens, other apps' sound (reels, music) pauses, then plays again.
    private var focus: AudioFocusRequest? = null

    private fun duck(on: Boolean) {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (on) {
            if (focus != null) return
            // Other apps pause (not just get quieter) while she listens, so she hears him over music.
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANT).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                .build()
            am.requestAudioFocus(req)
            focus = req
        } else {
            focus?.let { am.abandonAudioFocusRequest(it) }
            focus = null
        }
    }

    private fun hasUsageAccess(): Boolean {
        val ops = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        } else {
            @Suppress("DEPRECATION")
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    /** The app most recently brought to the front (package name), or null. */
    private fun foregroundApp(): String? {
        if (!hasUsageAccess()) return null
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - 10 * 60 * 1000, now)
        val e = UsageEvents.Event()
        var last: String? = null
        @Suppress("DEPRECATION")
        val foreground = UsageEvents.Event.MOVE_TO_FOREGROUND
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            if (e.eventType == foreground) last = e.packageName
        }
        return last
    }

    /** Apps he used lately, most recent first. */
    private fun recentApps(hours: Int): List<String> {
        if (!hasUsageAccess()) return emptyList()
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - hours * 3600L * 1000L, now)
        val e = UsageEvents.Event()
        val order = LinkedHashMap<String, Long>()
        @Suppress("DEPRECATION")
        val foreground = UsageEvents.Event.MOVE_TO_FOREGROUND
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            if (e.eventType == foreground) order[e.packageName] = e.timeStamp
        }
        return order.entries.sortedByDescending { it.value }.map { it.key }
    }

    /** Apps playing sound right now (needs message reading on; else empty). */
    private fun playingApps(): List<String> = try {
        val msm = getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
        msm.getActiveSessions(ComponentName(this, YuraNotifyService::class.java))
            .filter { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            .map { it.packageName }
    } catch (e: Exception) {
        emptyList()
    }

    private fun homeApp(): String? {
        val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val r = packageManager.resolveActivity(i, PackageManager.MATCH_DEFAULT_ONLY)
        return r?.activityInfo?.packageName
    }

    private fun startCapture(result: MethodChannel.Result) {
        if (CaptureService.active) {
            result.success(true)
            return
        }
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        pendingCapture = result
        // Android shows its own "start recording / casting?" question here, every time.
        @Suppress("DEPRECATION")
        startActivityForResult(mpm.createScreenCaptureIntent(), captureRequest)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != captureRequest) return
        val r = pendingCapture
        pendingCapture = null
        if (resultCode != RESULT_OK || data == null) {
            r?.success(false)
            return
        }
        val i = Intent(this, CaptureService::class.java)
            .putExtra("resultCode", resultCode)
            .putExtra("data", data)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(i) else startService(i)
        r?.success(true)
    }
}
