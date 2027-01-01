package com.cricloop.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cricloop/score").setMethodCallHandler { call, result ->
            when (call.method) {
                "site" -> { Score.saveSite(this, call.argument<String>("site") ?: ""); ScoreWidget.refresh(this); result.success(true) }
                "pinned" -> result.success(ScoreService.code)
                "pin" -> {
                    val code = call.argument<String>("code") ?: ""
                    if (code.isEmpty() || !NotificationManagerCompat.from(this).areNotificationsEnabled()) {
                        if (Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 7)
                        result.success(false)
                    } else {
                        Score.saveSite(this, call.argument<String>("site") ?: "")
                        result.success(ScoreService.start(this, code))
                    }
                }
                "unpin" -> { ScoreService.stop(this); result.success(true) }
                "awake" -> {
                    val keep = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.argument<String>("on").isNullOrEmpty()) window.clearFlags(keep) else window.addFlags(keep)
                    result.success(true)
                }
                "widget" -> {
                    val m = AppWidgetManager.getInstance(this)
                    result.success(Build.VERSION.SDK_INT >= 26 && m.isRequestPinAppWidgetSupported && m.requestPinAppWidget(ComponentName(this, ScoreWidget::class.java), null, null))
                }
                else -> result.notImplemented()
            }
        }
    }
}
