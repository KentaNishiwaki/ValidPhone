// ValidPhone - SIP softphone for your own PBX
// Copyright (C) 2026 Valid Code Co., Ltd.
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published
// by the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

package jp.validcode.validphone.phone

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import jp.validcode.validphone.MainActivity
import jp.validcode.validphone.R

/**
 * Call notifications: the full-screen incoming call (shown over the lock
 * screen) and the ongoing call, both in Android's call style. This plays the
 * role CallKit plays on iOS. The ringtone itself is played by Linphone.
 */
object CallNotifications {
    private const val TAG = "ValidPhone"
    const val CHANNEL_INCOMING = "incoming_call"
    const val CHANNEL_ONGOING = "ongoing_call"
    const val CHANNEL_MISSED = "missed_call"
    const val CALL_ID = 1
    private const val MISSED_ID = 2

    const val ACTION_SHOW_CALL = "jp.validcode.validphone.SHOW_CALL"
    const val ACTION_ANSWER = "jp.validcode.validphone.ANSWER"
    const val ACTION_HANG_UP = "jp.validcode.validphone.HANG_UP"
    const val ACTION_SHOW_HISTORY = "jp.validcode.validphone.SHOW_HISTORY"

    fun createChannels(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_INCOMING, "着信", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "着信の通知(着信音はアプリが鳴らします)"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ONGOING, "通話中", NotificationManager.IMPORTANCE_LOW).apply {
                description = "通話中の表示"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setShowBadge(false)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_MISSED, "不在着信", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "応答できなかった着信"
                setShowBadge(true)
            },
        )
    }

    private fun activityIntent(context: Context, action: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            this.action = action
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(
            context, requestCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun hangUpIntent(context: Context): PendingIntent {
        val intent = Intent(context, CallActionReceiver::class.java).apply { action = ACTION_HANG_UP }
        return PendingIntent.getBroadcast(
            context, 3, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Notification for the current call, or null when there is none. */
    fun buildCallNotification(context: Context): Notification? {
        val call = PhoneManager.currentCall ?: return null
        val state = PhoneManager.callStateString(call.state)
        val address = call.remoteAddress
        val number = address.username ?: ""
        val name = address.displayName?.takeIf { it.isNotEmpty() }
            ?: number.ifEmpty { "ValidPhone" }
        val caller = Person.Builder().setName(name).setImportant(true).build()
        val content = activityIntent(context, ACTION_SHOW_CALL, 1)
        val incoming = state == "incoming"

        val style = if (incoming) {
            NotificationCompat.CallStyle.forIncomingCall(
                caller, hangUpIntent(context), activityIntent(context, ACTION_ANSWER, 2),
            )
        } else {
            NotificationCompat.CallStyle.forOngoingCall(caller, hangUpIntent(context))
        }
        val text = when (state) {
            "incoming" -> "着信中"
            "outgoing" -> "発信中"
            "held" -> "保留中"
            "heldByRemote" -> "相手が保留中"
            else -> "通話中"
        }

        val builder = NotificationCompat.Builder(context, if (incoming) CHANNEL_INCOMING else CHANNEL_ONGOING)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle(name)
            .setContentText(if (number.isNotEmpty() && number != name) "$text ($number)" else text)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setPriority(if (incoming) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_DEFAULT)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setContentIntent(content)
        if (incoming) {
            // Shown full screen over the lock screen, like CallKit on iOS.
            builder.setFullScreenIntent(content, true)
        } else {
            builder.setUsesChronometer(state != "outgoing")
                .setWhen(System.currentTimeMillis() - call.duration * 1000L)
        }
        try {
            builder.setStyle(style)
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "call style not available: $e")
        }
        return builder.build()
    }

    /** Foreground service types for the current call (microphone only once the call is up). */
    fun serviceTypes(context: Context): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return 0
        var types = ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL
        val state = PhoneManager.currentCall?.let { PhoneManager.callStateString(it.state) }
        val micGranted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        if (micGranted && state != null && state != "incoming") {
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        return types
    }

    fun showMissed(context: Context, caller: String) {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        val count = PhoneManager.missedCallsCount
        val n = NotificationCompat.Builder(context, CHANNEL_MISSED)
            .setSmallIcon(R.drawable.ic_stat_call_missed)
            .setContentTitle(if (count > 1) "不在着信 ${count}件" else "不在着信")
            .setContentText(caller)
            .setCategory(NotificationCompat.CATEGORY_MISSED_CALL)
            .setAutoCancel(true)
            .setNumber(count)
            .setContentIntent(activityIntent(context, ACTION_SHOW_HISTORY, 4))
            .build()
        try {
            NotificationManagerCompat.from(context).notify(MISSED_ID, n)
        } catch (e: SecurityException) {
            Log.w(TAG, "missed call notification not allowed: $e")
        }
    }

    fun cancelMissed(context: Context) {
        NotificationManagerCompat.from(context).cancel(MISSED_ID)
    }
}

/**
 * Foreground service that runs while a call exists (ringing, dialing or
 * talking). It keeps the process and the microphone alive when the app is
 * in the background and carries the call notification.
 */
class CallService : Service() {
    companion object {
        private const val TAG = "ValidPhone"

        /** startForegroundService() was called and onStartCommand() has not run yet. */
        private var starting = false

        /** Start the service or refresh its notification for the current call. */
        fun update(context: Context) {
            if (PhoneManager.currentCall == null) {
                stop(context)
                return
            }
            try {
                ContextCompat.startForegroundService(context, Intent(context, CallService::class.java))
                starting = true
            } catch (e: Exception) {
                // Android 12+ may refuse a foreground service from the background:
                // still show the (full-screen) call notification.
                Log.w(TAG, "cannot start call service: $e")
                val n = CallNotifications.buildCallNotification(context) ?: return
                try {
                    NotificationManagerCompat.from(context).notify(CallNotifications.CALL_ID, n)
                } catch (se: SecurityException) {
                    Log.w(TAG, "call notification not allowed: $se")
                }
            }
        }

        fun stop(context: Context) {
            // Stopping before startForeground() would crash the app: when the
            // service is still starting it stops itself (no call left).
            if (!starting) context.stopService(Intent(context, CallService::class.java))
            NotificationManagerCompat.from(context).cancel(CallNotifications.CALL_ID)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        starting = false
        val n = CallNotifications.buildCallNotification(this)
        if (n == null) {
            // Must still enter the foreground once started that way.
            val placeholder = NotificationCompat.Builder(this, CallNotifications.CHANNEL_ONGOING)
                .setSmallIcon(R.drawable.ic_stat_call)
                .setContentTitle("ValidPhone")
                .build()
            startInForeground(placeholder, if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL else 0)
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        startInForeground(n, CallNotifications.serviceTypes(this))
        return START_NOT_STICKY
    }

    private fun startInForeground(n: Notification, types: Int) {
        try {
            ServiceCompat.startForeground(this, CallNotifications.CALL_ID, n, types)
        } catch (e: Exception) {
            Log.w(TAG, "startForeground failed (types=$types): $e")
            try {
                // Retry without the microphone type (not allowed from the background).
                val phoneOnly = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL else 0
                ServiceCompat.startForeground(this, CallNotifications.CALL_ID, n, phoneOnly)
            } catch (e2: Exception) {
                Log.e(TAG, "startForeground failed: $e2")
            }
        }
    }

    override fun onDestroy() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}

/** Decline / hang up button of the call notification. */
class CallActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == CallNotifications.ACTION_HANG_UP) {
            PhoneManager.start(context)
            PhoneManager.hangUp()
        }
    }
}
