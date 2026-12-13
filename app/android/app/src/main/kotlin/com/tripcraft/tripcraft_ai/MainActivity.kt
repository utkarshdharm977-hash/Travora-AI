package com.tripcraft.tripcraft_ai

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ALARM_CHANNEL = "com.tripcraft.tripcraft_ai/alarm"
        private const val NOTIFICATION_PERMISSION_REQUEST = 9091
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startAlarm" -> {
                        val intensity = call.argument<String>("intensity") ?: "extreme"
                        val playSound = call.argument<Boolean>("playSound") ?: true
                        TripAlarmEngine.startAlarm(
                            this,
                            intensity = intensity,
                            playSound = playSound,
                        )
                        result.success(true)
                    }
                    "stopAlarm" -> {
                        TripAlarmEngine.stopAlarm(this)
                        result.success(true)
                    }
                    "vibratePulse" -> {
                        val intensity = call.argument<String>("intensity") ?: "extreme"
                        TripAlarmEngine.pulseVibration(this, intensity = intensity)
                        result.success(true)
                    }
                    "scheduleAlarm" -> {
                        val id = call.argument<Int>("id") ?: 1001
                        val triggerAtMillis = call.argument<Number>("triggerAtMillis")?.toLong()
                            ?: System.currentTimeMillis()
                        val title = call.argument<String>("title") ?: "Travora Trip Alarm"
                        val body = call.argument<String>("body")
                            ?: "Check your packing & departure schedule!"
                        val intensity = call.argument<String>("intensity") ?: "extreme"
                        val playSound = call.argument<Boolean>("playSound") ?: true
                        TripAlarmEngine.scheduleNativeAlarm(
                            this,
                            requestCode = id,
                            triggerAtMillis = triggerAtMillis,
                            title = title,
                            body = body,
                            intensity = intensity,
                            playSound = playSound,
                        )
                        result.success(true)
                    }
                    "cancelAlarm" -> {
                        val id = call.argument<Int>("id") ?: 1001
                        TripAlarmEngine.cancelNativeAlarm(this, requestCode = id)
                        result.success(true)
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted = ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS,
                            ) == PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    NOTIFICATION_PERMISSION_REQUEST,
                                )
                            }
                            result.success(granted)
                        } else {
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
