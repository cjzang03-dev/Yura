package com.hiro.yura

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.view.accessibility.AccessibilityEvent

/**
 * "Yura touch helper": lets tiny Yura swipe reels when Hiro asks
 * ("Hey Yura, scroll"). It only performs swipes and taps on request.
 * It does not read the screen (no window content, no events used).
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

    /** next (swipe up), back (swipe down), like (double tap), pause (tap). */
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
}
