package com.hiro.yura

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * "Yura touch helper": lets tiny Yura swipe reels when Hiro asks
 * ("Hey Yura, scroll"), and type a message into the chat box of the app
 * that's open, then tap Send only after Hiro says yes. It looks at the
 * screen only while doing one of these, when he asks. Nothing is saved.
 */
class YuraTouchService : AccessibilityService() {
    companion object {
        @Volatile
        var instance: YuraTouchService? = null
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        instance = null
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    /**
     * Wi-Fi / mobile data: newer Android doesn't let apps switch these, so she
     * pulls down the quick settings, taps that tile, and closes them again.
     * [isOn] reads the real state, so she only taps when it needs changing.
     */
    fun flipTile(what: String, on: Boolean, isOn: () -> Boolean?, done: (String) -> Unit) {
        val h = android.os.Handler(android.os.Looper.getMainLooper())
        if (isOn() == on) return done("already")
        performGlobalAction(GLOBAL_ACTION_QUICK_SETTINGS)
        h.postDelayed({
            val tile = findTile(what)
            if (tile == null) {
                closeShade()
                done("notfound")
                return@postDelayed
            }
            var n: AccessibilityNodeInfo? = tile
            while (n != null && !n.isClickable) n = n.parent
            (n ?: tile).performAction(AccessibilityNodeInfo.ACTION_CLICK)
            h.postDelayed({ closeShade() }, 700)
            // Switching takes a moment (Wi-Fi turning on): check for up to ~4 s.
            var tries = 0
            fun check() {
                val now = isOn()
                when {
                    now == on -> done("done")
                    ++tries >= 10 -> done(if (now == null) "maybe" else "failed")
                    else -> h.postDelayed({ check() }, 400)
                }
            }
            h.postDelayed({ check() }, 600)
        }, 900)
    }

    /** Closes the pulled-down quick settings (one step, so the app under them isn't sent "back"). */
    private fun closeShade() {
        if (android.os.Build.VERSION.SDK_INT >= 31) performGlobalAction(GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE)
        else performGlobalAction(GLOBAL_ACTION_BACK)
    }

    private fun findTile(what: String): AccessibilityNodeInfo? {
        val roots = mutableListOf<AccessibilityNodeInfo>()
        try {
            windows?.forEach { w -> w.root?.let { roots.add(it) } }
        } catch (_: Exception) {}
        rootInActiveWindow?.let { roots.add(0, it) }
        fun label(n: AccessibilityNodeInfo): String =
            "${n.text ?: ""} ${n.contentDescription ?: ""}".lowercase().replace('\u2011', '-').replace('\u2010', '-')
        fun matches(n: AccessibilityNodeInfo): Boolean {
            val l = label(n)
            return if (what == "wifi") Regex("wi-?fi|wlan").containsMatchIn(l)
            else Regex("mobile data|cellular|^\\s*data\\b|mobile network|data connection").containsMatchIn(l)
        }
        for (root in roots) {
            val stack = ArrayDeque<AccessibilityNodeInfo>()
            stack.add(root)
            var seen = 0
            while (stack.isNotEmpty() && seen < 3000) {
                val n = stack.removeFirst()
                seen++
                if (n.packageName?.toString() == "com.android.systemui" && matches(n)) return n
                for (i in 0 until n.childCount) n.getChild(i)?.let { stack.add(it) }
            }
        }
        return null
    }

    /** next (swipe up), back (swipe down), like (double tap), pause (tap). */
    /** The phone's own buttons: recent apps, home, back. */
    fun global(kind: String): Boolean = when (kind) {
        "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
        "home" -> performGlobalAction(GLOBAL_ACTION_HOME)
        "back" -> performGlobalAction(GLOBAL_ACTION_BACK)
        else -> false
    }

    fun gesture(kind: String): Boolean {
        val dm = resources.displayMetrics
        val w = dm.widthPixels.toFloat()
        val h = dm.heightPixels.toFloat()
        val cx = w * 0.5f
        val builder = GestureDescription.Builder()
        when (kind) {
            "next", "back" -> {
                val from = if (kind == "next") h * 0.72f else h * 0.28f
                val to = if (kind == "next") h * 0.22f else h * 0.78f
                val p = Path().apply { moveTo(cx, from); lineTo(cx, to) }
                builder.addStroke(GestureDescription.StrokeDescription(p, 0, 260))
            }
            "pause" -> {
                val p = Path().apply { moveTo(cx, h * 0.45f) }
                builder.addStroke(GestureDescription.StrokeDescription(p, 0, 40))
            }
            "like" -> {
                val p1 = Path().apply { moveTo(cx, h * 0.45f) }
                val p2 = Path().apply { moveTo(cx, h * 0.45f) }
                builder.addStroke(GestureDescription.StrokeDescription(p1, 0, 40))
                builder.addStroke(GestureDescription.StrokeDescription(p2, 140, 40))
            }
            else -> return false
        }
        return dispatchGesture(builder.build(), null, null)
    }

    /** The message box of the open chat (the focused one, else the lowest on screen). */
    private fun messageBox(): AccessibilityNodeInfo? {
        val root = rootInActiveWindow ?: return null
        var best: AccessibilityNodeInfo? = null
        var bestBottom = -1
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        val r = android.graphics.Rect()
        while (queue.isNotEmpty()) {
            val n = queue.removeFirst()
            if (n.isEditable && n.isVisibleToUser) {
                if (n.isFocused) return n
                n.getBoundsInScreen(r)
                if (r.bottom > bestBottom) {
                    bestBottom = r.bottom
                    best = n
                }
            }
            for (i in 0 until n.childCount) n.getChild(i)?.let { queue.add(it) }
        }
        return best
    }

    /** The app that's on screen now (package name). */
    fun screenApp(): String = rootInActiveWindow?.packageName?.toString() ?: ""

    /** Writes [text] into the chat box (replacing what's there). */
    fun typeText(text: String): Boolean {
        val box = messageBox() ?: return false
        box.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
        val args = Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text) }
        return box.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    /** What's written in the chat box now (to check before sending). */
    fun boxText(): String? {
        val box = messageBox() ?: return null
        if (android.os.Build.VERSION.SDK_INT >= 26 && box.isShowingHintText) return ""
        return box.text?.toString() ?: ""
    }

    /** Taps the app's Send button. */
    fun tapSend(): Boolean {
        val root = rootInActiveWindow ?: return false
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        val words = Regex("^(send|send message|send sms|send mms|send text|sent|submit)$", RegexOption.IGNORE_CASE)
        while (queue.isNotEmpty()) {
            val n = queue.removeFirst()
            val id = n.viewIdResourceName ?: ""
            val label = (n.contentDescription ?: n.text)?.toString()?.trim() ?: ""
            if (n.isVisibleToUser && !n.isEditable && (id.endsWith(":id/send") || id.endsWith("send_button") || id.endsWith(":id/send_btn") || words.matches(label))) {
                var c: AccessibilityNodeInfo? = n
                while (c != null && !c.isClickable) c = c.parent
                if (c != null && c.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
            }
            for (i in 0 until n.childCount) n.getChild(i)?.let { queue.add(it) }
        }
        return false
    }
}
