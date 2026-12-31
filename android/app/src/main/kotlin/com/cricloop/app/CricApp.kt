package com.cricloop.app

import android.app.Application
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import org.json.JSONObject

/** Joins the Firebase project of the site before anything else, so its messages also come while the app is closed. */
class CricApp : Application() {
    override fun onCreate() {
        super.onCreate()
        try {
            val saved = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).getString("flutter.push", null) ?: return
            val j = JSONObject(saved)
            if (FirebaseApp.getApps(this).isEmpty()) FirebaseApp.initializeApp(this, FirebaseOptions.Builder().setApiKey(j.getString("key")).setApplicationId(j.getString("app")).setGcmSenderId(j.getString("sender")).setProjectId(j.getString("project")).build())
        } catch (_: Exception) { /* without it the app only has no messages */ }
    }
}
