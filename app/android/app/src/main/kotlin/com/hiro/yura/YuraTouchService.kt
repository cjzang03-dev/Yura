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
        /** Screen reading happens here, never on the main thread. */
        val worker: java.util.concurrent.ExecutorService = java.util.concurrent.Executors.newSingleThreadExecutor()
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
        h.postDelayed({ worker.execute {
            val tile = try { findTile(what) } catch (_: Exception) { null }
            h.post { tapTile(tile, on, isOn, done) }
        } }, 900)
    }

    private fun tapTile(tile: AccessibilityNodeInfo?, on: Boolean, isOn: () -> Boolean?, done: (String) -> Unit) {
        val h = android.os.Handler(android.os.Looper.getMainLooper())
        run {
            if (tile == null) {
                closeShade()
                done("notfound")
                return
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
        }
    }

    private fun screenRoots(): List<AccessibilityNodeInfo> {
        val roots = mutableListOf<AccessibilityNodeInfo>()
        rootInActiveWindow?.let { roots.add(it) }
        try {
            windows?.forEach { w -> w.root?.let { r -> if (roots.none { it.windowId == r.windowId }) roots.add(r) } }
        } catch (_: Exception) {}
        // Not her own tiny self floating on top.
        return roots.filter { it.packageName?.toString() != "com.hiro.yura" }
    }

    private fun words(n: AccessibilityNodeInfo): String {
        val w = (n.text?.toString()?.takeIf { it.isNotBlank() } ?: n.contentDescription?.toString() ?: "").trim()
        return if (w.isNotEmpty() || !n.isClickable) w else iconName(n)
    }

    /**
     * A button with no words (an icon: ❤️ 🔍 ➕): its name from the app's own
     * id, "row_feed_button_like" → "like icon", so she can still press it.
     */
    private fun iconName(n: AccessibilityNodeInfo): String {
        val id = n.viewIdResourceName?.substringAfter('/') ?: return ""
        val skip = setOf("row", "feed", "button", "btn", "iv", "img", "image", "icon", "ic", "view", "layout", "container",
            "action", "bar", "tab", "item", "imageview", "textview", "holder", "wrapper", "frame", "main", "id")
        val parts = id.replace(Regex("([a-z])([A-Z])"), "$1_$2").lowercase().split('_', '-', '.')
            .filter { it.isNotEmpty() && it !in skip && !it.all { c -> c.isDigit() } }
        return if (parts.isEmpty()) "" else parts.joinToString(" ") + " icon"
    }

    private fun norm(s: String) = s.lowercase().replace(Regex("[^\\p{L}\\p{N} ]"), " ").replace(Regex("\\s+"), " ").trim()

    private fun walk(each: (AccessibilityNodeInfo) -> Unit) {
        for (root in screenRoots()) {
            val queue = ArrayDeque<AccessibilityNodeInfo>()
            queue.add(root)
            var seen = 0
            while (queue.isNotEmpty() && seen < 1500) {
                val n = queue.removeFirst()
                seen++
                try {
                    if (!n.isVisibleToUser) continue // off screen: nothing to press there
                    each(n)
                    for (i in 0 until n.childCount) n.getChild(i)?.let { queue.add(it) }
                } catch (_: Exception) {}
            }
        }
    }

    /**
     * Presses the button whose words (or spoken label) match [label], on the
     * screen he's looking at ("Reels", "Search", "Like"). Returns the words of
     * what she pressed, or "" if nothing matched.
     */
    fun tapLabel(label: String): String {
        val hit = findLabel(label) ?: return ""
        var c: AccessibilityNodeInfo? = hit
        while (c != null && !c.isClickable) c = c.parent
        val done = if (c != null) c.performAction(AccessibilityNodeInfo.ACTION_CLICK) else false
        if (!done) {
            // Not a normal button: a real tap in its middle.
            val r = android.graphics.Rect()
            hit.getBoundsInScreen(r)
            val p = Path().apply { moveTo(r.exactCenterX(), r.exactCenterY()) }
            dispatchGesture(GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(p, 0, 50)).build(), null, null)
        }
        return words(hit)
    }

    /** Where a node's middle is on the screen, in dp (tiny Yura's units). */
    private fun spotOf(n: AccessibilityNodeInfo): Map<String, Double> {
        val r = android.graphics.Rect()
        n.getBoundsInScreen(r)
        val d = resources.displayMetrics.density.toDouble()
        return mapOf("x" to r.exactCenterX() / d, "y" to r.exactCenterY() / d)
    }

    /** Where the button with these words is (so tiny Yura can run there first), or null. */
    fun labelSpot(label: String): Map<String, Double>? = findLabel(label)?.let { spotOf(it) }

    /** Where the message box is, or null. */
    fun boxSpot(): Map<String, Double>? = messageBox()?.let { spotOf(it) }

    private fun findLabel(label: String): AccessibilityNodeInfo? {
        val want = norm(label)
        if (want.isEmpty()) return null
        var best: AccessibilityNodeInfo? = null
        var bestScore = 0
        walk { n ->
            if (!n.isVisibleToUser) return@walk
            val have = norm(words(n))
            if (have.isEmpty()) return@walk
            val score = when {
                have == want -> 4
                have.startsWith("$want ") || have.endsWith(" $want") -> 3
                Regex("\\b${Regex.escape(want)}\\b").containsMatchIn(have) && have.length < want.length + 25 -> 2
                else -> 0
            }
            if (score > bestScore) {
                bestScore = score
                best = n
            }
        }
        return best
    }

    /**
     * The words on the screen he's looking at, top to bottom, so she
     * understands it ("[button] Reels", "[box] Search", plain text). Only when
     * he asks about his screen or gives her a task; nothing is kept.
     */
    fun screenText(): String {
        val lines = mutableListOf<String>()
        var size = 0
        val root = rootInActiveWindow ?: return ""
        if (root.packageName?.toString() == "com.hiro.yura") return ""
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var seen = 0
        while (queue.isNotEmpty() && seen < 1500 && size < 3000) {
            val n = queue.removeFirst()
            seen++
            try {
                if (!n.isVisibleToUser) continue
                val w = words(n).replace(Regex("\\s+"), " ")
                if (w.isNotEmpty() && w.length <= 300) {
                    val line = when {
                        n.isEditable -> "[box] $w"
                        n.isClickable || n.parent?.isClickable == true -> "[button] $w"
                        else -> w
                    }
                    if (lines.lastOrNull() != line) {
                        lines.add(line)
                        size += line.length + 1
                    }
                }
                for (i in 0 until n.childCount) n.getChild(i)?.let { queue.add(it) }
            } catch (_: Exception) {}
        }
        return lines.joinToString("\n")
    }

    /** The buttons and words she can see (to tell him what's there). */
    fun screenLabels(): List<String> {
        val out = LinkedHashSet<String>()
        walk { n ->
            if (n.isVisibleToUser && (n.isClickable || n.parent?.isClickable == true)) {
                val w = words(n)
                if (w.isNotEmpty() && w.length <= 40) out.add(w)
            }
        }
        return out.take(40)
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
