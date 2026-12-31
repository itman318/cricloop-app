package com.cricloop.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import kotlin.concurrent.thread

/** The match of the moment on the Home Screen. Follows a live match every two minutes while the screen is on, at a tap, and else every half hour. */
class ScoreWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = load(c)
    override fun onDisabled(c: Context) { c.getSystemService(AlarmManager::class.java).cancel(again(c)) }
    override fun onReceive(c: Context, i: Intent) {
        if (i.action == AGAIN) load(c) else super.onReceive(c, i)
    }

    private fun load(c: Context) {
        val wait = goAsync()
        val app = c.applicationContext
        thread {
            try {
                val m = Score.best(app)
                show(app, m)
                if (m != null && Score.live(m) && any(app)) app.getSystemService(AlarmManager::class.java).set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + 120_000L, again(app))
            } finally { wait.finish() }
        }
    }

    companion object {
        private const val AGAIN = "com.cricloop.app.AGAIN"
        private fun me(c: Context) = ComponentName(c, ScoreWidget::class.java)
        private fun any(c: Context) = AppWidgetManager.getInstance(c).getAppWidgetIds(me(c)).isNotEmpty()
        private fun again(c: Context): PendingIntent = PendingIntent.getBroadcast(c, 2, Intent(c, ScoreWidget::class.java).setAction(AGAIN), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        fun refresh(c: Context) { if (any(c)) c.sendBroadcast(Intent(c, ScoreWidget::class.java).setAction(AGAIN)) }

        /** No match: what stands there stays, except in a new widget. */
        fun show(c: Context, m: JSONObject?) {
            if (!any(c)) return
            val v = RemoteViews(c.packageName, R.layout.widget_score)
            v.setOnClickPendingIntent(R.id.again, again(c))
            v.setOnClickPendingIntent(R.id.box, Score.open(c, m?.optString("code") ?: ""))
            val man = AppWidgetManager.getInstance(c)
            if (m == null) {
                if (Score.site(c).isNotEmpty()) v.setTextViewText(R.id.note, "No connection. Tap the arrow to try again.")
                return man.partiallyUpdateAppWidget(man.getAppWidgetIds(me(c)), v)
            }
            v.setViewVisibility(R.id.live, if (m.optString("st") == "live") View.VISIBLE else View.GONE)
            v.setTextViewText(R.id.what, Score.what(m))
            for ((i, id) in listOf(R.id.team1 to R.id.score1, R.id.team2 to R.id.score2).withIndex()) {
                val t = Score.team(m, i)
                v.setTextViewText(id.first, t.optString("n"))
                v.setTextViewText(id.second, Score.score(t))
            }
            v.setTextViewText(R.id.note, Score.note(c, m))
            man.updateAppWidget(me(c), v)
        }
    }
}
