package com.cricloop.app

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.DateFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Reads scores from the site for the notification and the widget, without starting the whole app. */
object Score {
    private fun own(c: Context) = c.getSharedPreferences("score", Context.MODE_PRIVATE)
    fun saveSite(c: Context, s: String) { if (s.startsWith("http")) own(c).edit().putString("site", s).apply() }
    fun site(c: Context): String = own(c).getString("site", "") ?: ""

    /** Never on the main thread. Null when nothing useful comes back. */
    fun read(c: Context, path: String): JSONObject? {
        val s = site(c)
        if (s.isEmpty()) return null
        var h: HttpURLConnection? = null
        return try {
            h = URL("$s/$path").openConnection() as HttpURLConnection
            h.connectTimeout = 7000
            h.readTimeout = 7000
            h.setRequestProperty("Accept", "application/json")
            if (h.responseCode != 200) null else JSONObject(h.inputStream.bufferedReader().use { it.readText() }).takeIf { it.optBoolean("ok") }
        } catch (_: Exception) { null } finally { h?.disconnect() }
    }

    fun match(c: Context, code: String): JSONObject? = read(c, "data/$code.app.json")?.optJSONObject("match") ?: read(c, "json/match/$code")?.optJSONObject("match")

    /** For the widget: the match in the notification bar, else one with a followed team, else the first of the home page. */
    fun best(c: Context): JSONObject? {
        ScoreService.code.takeIf { it.isNotEmpty() }?.let { code -> match(c, code)?.let { return it } }
        val l = read(c, "json/home")?.optJSONArray("matches") ?: return null
        val all = (0 until l.length()).mapNotNull { l.optJSONObject(it) }
        val mine = try {
            JSONObject(c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).getString("flutter.follows", "{}") ?: "{}").keys().asSequence().filter { it.startsWith("team:") }.map { it.substring(5).toInt() }.toSet()
        } catch (_: Exception) { emptySet() }
        return all.firstOrNull { live(it) && (team(it, 0).optInt("id") in mine || team(it, 1).optInt("id") in mine) } ?: all.firstOrNull { live(it) }
            ?: all.firstOrNull { team(it, 0).optInt("id") in mine || team(it, 1).optInt("id") in mine } ?: all.firstOrNull()
    }

    fun live(m: JSONObject) = m.optString("st") == "live" || m.optString("st") == "break"
    fun over(m: JSONObject) = m.optString("st") == "completed"
    fun team(m: JSONObject, i: Int): JSONObject = m.optJSONArray("t")?.optJSONObject(i) ?: JSONObject()
    fun score(t: JSONObject): String = t.optString("score") + (t.optString("ov").takeIf { it.isNotEmpty() && t.optString("score").isNotEmpty() }?.let { " ($it)" } ?: "")
    fun what(m: JSONObject): String = listOf(m.optJSONObject("series")?.optString("s") ?: "", m.optString("title")).filter { it.isNotEmpty() }.joinToString(", ")
    fun note(c: Context, m: JSONObject): String {
        if (m.optString("st") != "upcoming" || m.optString("note").isNotEmpty()) return m.optString("note")
        return try {
            val f = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
            val d: Date = f.parse(m.optString("start")) ?: return ""
            SimpleDateFormat("EEE d MMM, ", Locale.US).format(d) + DateFormat.getTimeInstance(DateFormat.SHORT).format(d)
        } catch (_: Exception) { "" }
    }

    /** "PAK 160/2 (16.2)   NZ 196/4 (20)" */
    fun line(m: JSONObject): String = (0..1).map { team(m, it) }.sortedByDescending { it.optBoolean("bat") }.joinToString("   ") { (it.optString("s") + " " + score(it)).trim() }

    fun open(c: Context, code: String): PendingIntent {
        val i = if (code.isEmpty()) Intent(c, MainActivity::class.java).setAction(Intent.ACTION_MAIN) else Intent(Intent.ACTION_VIEW, Uri.parse("${site(c)}/m/$code"), c, MainActivity::class.java)
        return PendingIntent.getActivity(c, code.hashCode(), i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}
