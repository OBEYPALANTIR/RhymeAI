package com.rhymeai.app.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.rhymeai.app.MainActivity
import com.rhymeai.app.R
import java.lang.ref.WeakReference

/**
 * Keeps the process and the microphone alive while a song memo records with the app in the
 * background, and shows the ongoing "Recording voice memo · <song>" notification with the
 * elapsed time, a Stop action and a tap that opens the recording song.
 *
 * [VoiceMemoService] still owns the MediaRecorder; this service records nothing. Its owner
 * (the ViewModel) calls [show] when a take starts, from the foreground, which is what Android 11+
 * requires for a microphone service, and [hide] when the take ends. Stop in the notification
 * calls [stopHandler], the owner's own Stop, so the take is finished and saved to its song.
 * Everything in the companion runs on the main thread.
 */
class VoiceMemoRecordingService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = WeakReference(this)
    }

    override fun onDestroy() {
        if (running?.get() === this) running = null
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                val handler = stopHandler
                // A stale notification (nothing records, or its owner is gone) just goes away.
                if (wanted != null && handler != null) handler() else finish()
            }
            else -> {
                // A start from startForegroundService must reach startForeground, even when the
                // take ended before the service was created; it then goes straight away.
                val showing = wanted ?: Showing(
                    intent?.getStringExtra(EXTRA_TITLE) ?: VoiceMemoSession.UNTITLED_SONG,
                    intent?.getLongExtra(EXTRA_STARTED_AT, System.currentTimeMillis()) ?: System.currentTimeMillis()
                )
                if (post(showing) && wanted == null) finish()
            }
        }
        return START_NOT_STICKY
    }

    /** Puts the notification up (or updates it); false, with the service gone, when Android refuses. */
    private fun post(showing: Showing): Boolean = try {
        val notification = notification(showing)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        true
    } catch (error: Exception) {
        // Android 14+ refuses a microphone service without the permission or from the background.
        // The memo still records while the app is open; only the background keep-alive is lost.
        Log.w(TAG, "The voice memo notification could not start", error)
        finish()
        false
    }

    private fun finish() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notification(showing: Showing): Notification {
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                getString(R.string.voice_memo_notification_channel),
                NotificationManager.IMPORTANCE_LOW
            ).apply { setShowBadge(false) }
        )
        val open = Intent(this, MainActivity::class.java)
            .setAction(ACTION_OPEN_EDITOR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val stop = Intent(this, VoiceMemoRecordingService::class.java).setAction(ACTION_STOP)
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_one_liner_mic)
            .setContentTitle(getString(R.string.voice_memo_notification_title, showing.songTitle))
            .setWhen(showing.startedAtMs)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(PendingIntent.getActivity(this, 0, open, flags))
            .addAction(
                R.drawable.ic_voice_memo_stop,
                getString(R.string.voice_memo_notification_stop),
                PendingIntent.getService(this, 1, stop, flags)
            )
            .build()
    }

    private class Showing(val songTitle: String, val startedAtMs: Long)

    companion object {
        private const val TAG = "VoiceMemoRecording"
        private const val CHANNEL_ID = "voice_memo_recording"
        private const val NOTIFICATION_ID = 4107
        const val ACTION_OPEN_EDITOR = "com.rhymeai.app.action.OPEN_RECORDING_EDITOR"
        private const val ACTION_SHOW = "com.rhymeai.app.action.SHOW_VOICE_MEMO"
        private const val ACTION_STOP = "com.rhymeai.app.action.STOP_VOICE_MEMO"
        private const val EXTRA_TITLE = "songTitle"
        private const val EXTRA_STARTED_AT = "startedAtMs"

        private var running: WeakReference<VoiceMemoRecordingService>? = null
        /** What the notification should show; null once the take has ended. */
        private var wanted: Showing? = null

        /** The notification's Stop: the memo's owner finishes the take and saves it to its song. */
        var stopHandler: (() -> Unit)? = null

        /** Puts the recording notification up for a take of [songTitle] that started at [startedAtMs]. */
        fun show(context: Context, songTitle: String, startedAtMs: Long) {
            val showing = Showing(songTitle, startedAtMs)
            wanted = showing
            running?.get()?.let { it.post(showing); return }
            try {
                ContextCompat.startForegroundService(
                    context,
                    Intent(context, VoiceMemoRecordingService::class.java)
                        .setAction(ACTION_SHOW)
                        .putExtra(EXTRA_TITLE, songTitle)
                        .putExtra(EXTRA_STARTED_AT, startedAtMs)
                )
            } catch (error: Exception) {
                // Refused (Android 12+ background start): the memo records while the app is open.
                Log.w(TAG, "The voice memo notification could not start", error)
            }
        }

        /** Takes the notification down and lets the process go back to normal priority. */
        fun hide() {
            wanted = null
            running?.get()?.finish()
        }

        /** Posts the notification again, e.g. once the notification permission is granted. */
        fun refresh() {
            val showing = wanted ?: return
            running?.get()?.post(showing)
        }
    }
}
