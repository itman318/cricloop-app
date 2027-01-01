package com.cricloop.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject

/** The score of one match in the notification bar, from the moment the person asks for it until the match ends. */
class ScoreService : Service() {
    companion object {
        @Volatile var code = ""
            private set
        private const val ID = 41
        private const val LONGEST = 11 * 3600 * 1000L

        fun start(c: Context, match: String): Boolean = try {
            ContextCompat.startForegroundService(c, Intent(c, ScoreService::class.java).putExtra("code", match))
            code = match
            true
        } catch (_: Exception) { false }

        /** Asked in the same line as start: to end the service before it has shown its notification closes the whole app. */
        fun stop(c: Context) {
            val i = Intent(c, ScoreService::class.java)
            val on = code.isNotEmpty()
            code = ""
            if (on) try { c.startService(i.setAction("stop")) } catch (_: Exception) { c.stopService(i) }
        }
    }

    private lateinit var work: Handler
    private var thread: HandlerThread? = null
    private var since = 0L
    private var shown = ""
    private var last: JSONObject? = null

    override fun onBind(i: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        thread = HandlerThread("score").also { it.start(); work = Handler(it.looper) }
        if (Build.VERSION.SDK_INT >= 26) getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("pinned", "Score in the notification bar", NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
    }

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        if (i?.action == "stop") {
            end(false)
            return START_NOT_STICKY
        }
        val asked = i?.getStringExtra("code") ?: ""
        if (asked != "") code = asked
        try {
            ServiceCompat.startForeground(this, ID, note(null), if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0)
        } catch (_: Exception) {
            code = ""
            stopSelf()
            return START_NOT_STICKY
        }
        if (code.isEmpty()) {
            end(false)
            return START_NOT_STICKY
        }
        since = SystemClock.elapsedRealtime()
        shown = ""
        work.removeCallbacksAndMessages(null)
        work.post(::tick)
        return START_NOT_STICKY
    }

    private fun tick() {
        val now = code
        if (now.isEmpty()) return
        val m = Score.match(this, now)
        if (code != now) return
        if (m != null) {
            last = m
            val key = Score.line(m) + m.optString("note") + m.optString("st")
            if (key != shown) {
                shown = key
                getSystemService(NotificationManager::class.java).notify(ID, note(m))
                ScoreWidget.show(this, m)
            }
            if (Score.over(m)) return end(true)
        }
        if (SystemClock.elapsedRealtime() - since > LONGEST) return end(false)
        val awake = getSystemService(PowerManager::class.java).isInteractive
        work.postDelayed(::tick, if (m == null) 30_000L else if (!awake) 90_000L else if (m.optString("st") == "live") 15_000L else 60_000L)
    }

    private fun note(m: JSONObject?): Notification {
        val b = NotificationCompat.Builder(this, "pinned").setSmallIcon(R.drawable.ic_note).setColor(0xFFC4213A.toInt()).setOnlyAlertOnce(true).setShowWhen(false)
            .setContentIntent(Score.open(this, code)).setCategory(NotificationCompat.CATEGORY_STATUS).setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        if (m == null) return b.setContentTitle("CricLoop").setContentText("Getting the score").setOngoing(true).build()
        b.setContentTitle(Score.line(m)).setContentText(Score.note(this, m)).setSubText(Score.what(m)).setOngoing(!Score.over(m)).setAutoCancel(Score.over(m))
        if (!Score.over(m)) b.addAction(0, "Stop", PendingIntent.getService(this, 1, Intent(this, ScoreService::class.java).setAction("stop"), PendingIntent.FLAG_IMMUTABLE))
        return b.build()
    }

    /** [keep]: the result stays until the person swipes it away. */
    private fun end(keep: Boolean) {
        val m = last
        work.removeCallbacksAndMessages(null)
        ServiceCompat.stopForeground(this, if (keep) ServiceCompat.STOP_FOREGROUND_DETACH else ServiceCompat.STOP_FOREGROUND_REMOVE)
        if (keep && m != null) getSystemService(NotificationManager::class.java).notify(ID, note(m))
        code = ""
        stopSelf()
    }

    /** Android 15 gives this kind of service six hours in a day. */
    override fun onTimeout(startId: Int, fgsType: Int) { end(false) }

    override fun onDestroy() {
        work.removeCallbacksAndMessages(null)
        thread?.quitSafely()
        super.onDestroy()
    }
}
