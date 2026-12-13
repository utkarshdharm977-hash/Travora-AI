package com.tripcraft.tripcraft_ai

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

class TripAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == TripAlarmEngine.ACTION_STOP_ALARM) {
            TripAlarmEngine.stopAlarm(context)
            return
        }

        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wakeLock = pm?.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "TravoraAI::TripAlarmWakeLock",
        )
        try {
            wakeLock?.acquire(15_000L)
            val title = intent.getStringExtra("title") ?: "Travora Trip Alarm"
            val body = intent.getStringExtra("body")
                ?: "Departure reminder! Check your packing list before leaving."
            val intensity = intent.getStringExtra("intensity") ?: "extreme"
            val playSound = intent.getBooleanExtra("playSound", true)

            TripAlarmEngine.startAlarm(context, intensity = intensity, playSound = playSound)
            TripAlarmEngine.showAlarmNotification(context, title = title, body = body)
        } finally {
            try {
                if (wakeLock?.isHeld == true) {
                    wakeLock.release()
                }
            } catch (_: Throwable) {
            }
        }
    }
}
