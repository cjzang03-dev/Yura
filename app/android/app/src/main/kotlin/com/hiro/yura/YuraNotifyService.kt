package com.hiro.yura

import android.app.Notification
import android.app.RemoteInput
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * "Yura message helper": sees new chat messages (WhatsApp, Messenger, SMS, Gmail…)
 * only after Hiro turns on Notification access for Yura. Nothing is saved:
 * the last few messages stay in memory so she can tell him who wrote and,
 * when he asks, read them or reply through the notification's own Reply button.
 */
class YuraNotifyService : NotificationListenerService() {
    data class Msg(val id: Int, val app: String, val pkg: String, val who: String, val group: String, val text: String, val time: Long)

    companion object {
        @Volatile
        var instance: YuraNotifyService? = null
        /** MainActivity forwards new messages to Yura while she's running. */
        @Volatile
        var onNew: ((Map<String, Any>) -> Unit)? = null

        val apps = mapOf(
            "com.whatsapp" to "WhatsApp",
            "com.whatsapp.w4b" to "WhatsApp Business",
            "com.facebook.orca" to "Messenger",
            "com.facebook.mlite" to "Messenger Lite",
            "com.instagram.android" to "Instagram",
            "org.telegram.messenger" to "Telegram",
            "org.thunderdog.challegram" to "Telegram",
            "com.viber.voip" to "Viber",
            "jp.naver.line.android" to "LINE",
            "com.tencent.mm" to "WeChat",
            "com.snapchat.android" to "Snapchat",
            "com.discord" to "Discord",
            "com.google.android.apps.messaging" to "Messages",
            "com.android.mms" to "Messages",
            "com.samsung.android.messaging" to "Messages",
            "com.vivo.message" to "Messages",
            "com.google.android.gm" to "Gmail",
            "com.microsoft.office.outlook" to "Outlook",
        )

        private val recent = ArrayList<Msg>()
        private val replies = HashMap<Int, Notification.Action>()
        private val lastText = HashMap<String, String>()
        private var nextId = 1

        @Synchronized
        fun list(): List<Map<String, Any>> = recent.map { it.toMap(replies.containsKey(it.id)) }

        private fun Msg.toMap(canReply: Boolean): Map<String, Any> =
            mapOf("id" to id, "app" to app, "who" to who, "group" to group, "text" to text, "time" to time, "canReply" to canReply)
    }

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val s = sbn ?: return
        val app = apps[s.packageName] ?: return
        val n = s.notification ?: return
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        val ex = n.extras ?: return
        var who = ex.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        var text = (ex.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: ex.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
        val group = if (Build.VERSION.SDK_INT >= 24) ex.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString() ?: "" else ""
        // Chat apps list the messages; the newest one is what's new.
        val msgs = if (Build.VERSION.SDK_INT >= 24) ex.getParcelableArray(Notification.EXTRA_MESSAGES) else null
        if (msgs != null && msgs.isNotEmpty()) {
            val last = msgs.last() as? Bundle
            if (last != null) {
                last.getCharSequence("text")?.let { text = it.toString() }
                val sender = last.getCharSequence("sender")?.toString()
                    ?: (if (Build.VERSION.SDK_INT >= 28) (last.getParcelable<android.os.Parcelable>("sender_person") as? android.app.Person)?.name?.toString() else null)
                // No sender means it's Hiro's own message (his reply shows in the list too).
                if (sender.isNullOrBlank()) return
                who = sender
            }
        }
        if (group.isNotEmpty() && who.startsWith("$group:")) who = who.removePrefix("$group:").trim()
        text = text.trim()
        if (who.isBlank() || text.isBlank()) return
        if (Regex("^\\d+ new messages?$|^checking for new messages|^\\d+ messages? from \\d+ chats?", RegexOption.IGNORE_CASE).containsMatchIn(text)) return
        val convo = "${s.packageName}|${s.key}"
        synchronized(Companion) {
            if (lastText[convo] == text) return // the same message shown again
            lastText[convo] = text
            val m = Msg(nextId++, app, s.packageName, who, group, text.take(600), System.currentTimeMillis())
            recent.add(m)
            n.actions?.firstOrNull { a -> a.remoteInputs?.any { it.allowFreeFormInput } == true }?.let { replies[m.id] = it }
            while (recent.size > 40) replies.remove(recent.removeAt(0).id)
            onNew?.invoke(m.toMap(replies.containsKey(m.id)))
        }
    }

    /** Replies through the notification's own Reply button (the app sends it). */
    fun reply(id: Int, text: String): Boolean {
        val a = synchronized(Companion) { replies[id] } ?: return false
        val inputs = a.remoteInputs ?: return false
        val intent = Intent()
        val bundle = Bundle()
        for (ri in inputs) bundle.putCharSequence(ri.resultKey, text)
        RemoteInput.addResultsToIntent(inputs, intent, bundle)
        return try {
            a.actionIntent.send(applicationContext, 0, intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}
