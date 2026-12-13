package com.tripcraft.tripcraft_ai

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

object TripAlarmEngine {
    const val CHANNEL_ID = "travora_trip_alarm_high"
    const val ACTION_STOP_ALARM = "com.tripcraft.tripcraft_ai.ACTION_STOP_ALARM"
    private const val NOTIFICATION_ID = 9088

    private var mediaPlayer: MediaPlayer? = null

    fun startAlarm(context: Context, intensity: String = "extreme", playSound: Boolean = true) {
        val appCtx = context.applicationContext
        startVibration(appCtx, intensity)
        if (playSound) {
            startRingtone(appCtx)
        }
    }

    fun stopAlarm(context: Context) {
        val appCtx = context.applicationContext
        try {
            mediaPlayer?.let { player ->
                if (player.isPlaying) {
                    player.stop()
                }
                player.release()
            }
        } catch (_: Throwable) {
        } finally {
            mediaPlayer = null
        }

        try {
            getVibrator(appCtx)?.cancel()
        } catch (_: Throwable) {
        }

        try {
            val nm = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(NOTIFICATION_ID)
        } catch (_: Throwable) {
        }
    }

    fun pulseVibration(context: Context, intensity: String = "extreme") {
        val vibrator = getVibrator(context.applicationContext) ?: return
        if (!vibrator.hasVibrator()) return
        val timings = longArrayOf(0, 260, 80, 320)
        val amp = when (intensity) {
            "standard" -> 150
            "high" -> 220
            else -> 255
        }
        val amplitudes = intArrayOf(0, amp, 0, amp)
        triggerWaveform(vibrator, timings, amplitudes, repeatIndex = -1)
    }

    fun scheduleNativeAlarm(
        context: Context,
        requestCode: Int,
        triggerAtMillis: Long,
        title: String,
        body: String,
        intensity: String,
        playSound: Boolean,
    ) {
        val appCtx = context.applicationContext
        val alarmManager = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(appCtx, TripAlarmReceiver::class.java).apply {
            putExtra("requestCode", requestCode)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("intensity", intensity)
            putExtra("playSound", playSound)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            appCtx,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP,
                        triggerAtMillis,
                        pendingIntent,
                    )
                } else {
                    alarmManager.setAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP,
                        triggerAtMillis,
                        pendingIntent,
                    )
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.setExact(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            }
        } catch (_: SecurityException) {
            alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
        }
    }

    fun cancelNativeAlarm(context: Context, requestCode: Int) {
        val appCtx = context.applicationContext
        val alarmManager = appCtx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(appCtx, TripAlarmReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            appCtx,
            requestCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pendingIntent != null) {
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    fun showAlarmNotification(context: Context, title: String, body: String) {
        val appCtx = context.applicationContext
        val nm = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = nm.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Trip & Packing Alarms",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "High-priority departure and packing reminder alarms"
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 750, 140, 750, 140, 1100)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                nm.createNotificationChannel(channel)
            }
        }

        val launchIntent = appCtx.packageManager.getLaunchIntentForPackage(appCtx.packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentPending = if (launchIntent != null) {
            PendingIntent.getActivity(
                appCtx,
                701,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else null

        val stopIntent = Intent(appCtx, TripAlarmReceiver::class.java).apply {
            action = ACTION_STOP_ALARM
        }
        val stopPending = PendingIntent.getBroadcast(
            appCtx,
            702,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appCtx, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(appCtx)
        }

        builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "Stop Alarm",
                    stopPending,
                ).build(),
            )

        if (contentPending != null) {
            builder.setContentIntent(contentPending)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                builder.setFullScreenIntent(contentPending, true)
            }
        }

        try {
            nm.notify(NOTIFICATION_ID, builder.build())
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted yet; vibration and sound still run.
        }
    }

    private fun startVibration(context: Context, intensity: String) {
        val vibrator = getVibrator(context) ?: return
        if (!vibrator.hasVibrator()) return
        try {
            vibrator.cancel()
        } catch (_: Throwable) {
        }

        val (timings, amplitudes) = when (intensity) {
            "standard" -> Pair(
                longArrayOf(0, 400, 350),
                intArrayOf(0, 170, 0),
            )
            "high" -> Pair(
                longArrayOf(0, 550, 180, 550, 220),
                intArrayOf(0, 225, 0, 225, 0),
            )
            else -> Pair(
                // EXTREME: continuous max-amplitude (255) heavy pulse
                longArrayOf(0, 750, 130, 750, 130, 1100, 170),
                intArrayOf(0, 255, 0, 255, 0, 255, 0),
            )
        }
        triggerWaveform(vibrator, timings, amplitudes, repeatIndex = 0)
    }

    private fun triggerWaveform(
        vibrator: Vibrator,
        timings: LongArray,
        amplitudes: IntArray,
        repeatIndex: Int,
    ) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = if (vibrator.hasAmplitudeControl()) {
                    VibrationEffect.createWaveform(timings, amplitudes, repeatIndex)
                } else {
                    VibrationEffect.createWaveform(timings, repeatIndex)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    val attrs = VibrationAttributes.Builder()
                        .setUsage(VibrationAttributes.USAGE_ALARM)
                        .build()
                    vibrator.vibrate(effect, attrs)
                } else {
                    @Suppress("DEPRECATION")
                    val audioAttrs = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(effect, audioAttrs)
                }
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(timings, repeatIndex)
            }
        } catch (_: Throwable) {
        }
    }

    private fun startRingtone(context: Context) {
        try {
            mediaPlayer?.let { player ->
                if (player.isPlaying) player.stop()
                player.release()
            }
            mediaPlayer = null

            val alarmUri: Uri? = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

            if (alarmUri == null) return

            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                setDataSource(context, alarmUri)
                isLooping = true
                prepare()
                start()
            }
            mediaPlayer = player
        } catch (_: Throwable) {
            mediaPlayer = null
        }
    }

    private fun getVibrator(context: Context): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }
}
