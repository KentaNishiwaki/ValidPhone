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

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import org.json.JSONObject
import org.linphone.core.Account
import org.linphone.core.AudioDevice
import org.linphone.core.Call
import org.linphone.core.CallLog
import org.linphone.core.Core
import org.linphone.core.CoreListenerStub
import org.linphone.core.Factory
import org.linphone.core.LogLevel
import org.linphone.core.MediaEncryption
import org.linphone.core.Reason
import org.linphone.core.RegistrationState
import org.linphone.core.TransportType

/**
 * Account settings entered by the user. Persisted by Linphone itself (its
 * config file in the app's files dir) so that a push-woken app can register
 * without Flutter. Same fields as the iOS version.
 */
data class AccountSettings(
    val username: String,
    val password: String,
    val domain: String, // PBX host, optionally with :port
    val authUserId: String, // optional, empty = same as username
    val displayName: String, // optional
    val transport: String, // "udp" | "tcp" | "tls" (used when not via proxy)
    val usePushProxy: Boolean, // register through our Flexisip proxy for push
    val proxyAddress: String, // e.g. "pbx.validcode.jp:5070"
) {
    companion object {
        /** Flexisip listens on 5070 next to the PBX (see the verified server setup). */
        const val DEFAULT_PROXY_PORT = 5070

        /** "<SIP server host>:5070", used when the push relay field is left empty. */
        fun defaultProxy(domain: String): String {
            val host = domain.split(":").first()
            return if (host.isEmpty()) "" else "$host:$DEFAULT_PROXY_PORT"
        }

        fun fromMap(m: Map<*, *>): AccountSettings {
            val domain = (m["domain"] as? String ?: "").trim()
            val proxy = (m["proxyAddress"] as? String ?: "").trim()
            return AccountSettings(
                username = (m["username"] as? String ?: "").trim(),
                password = m["password"] as? String ?: "",
                domain = domain,
                authUserId = (m["authUserId"] as? String ?: "").trim(),
                displayName = m["displayName"] as? String ?: "",
                transport = (m["transport"] as? String ?: "udp").lowercase(),
                usePushProxy = m["usePushProxy"] as? Boolean ?: true,
                proxyAddress = proxy.ifEmpty { defaultProxy(domain) },
            )
        }
    }
}

class PhoneException(message: String) : Exception(message)

/**
 * Owns the Linphone Core: account registration, calls and push.
 * It is started from [jp.validcode.validphone.ValidPhoneApplication] (before
 * Flutter) so that an FCM push that wakes a killed app can receive the call.
 * Everything runs on the main thread (Linphone auto-iterates on it).
 */
@SuppressLint("StaticFieldLeak")
object PhoneManager {
    private const val TAG = "ValidPhone"
    private const val PREFS = "validphone"
    private const val KEY_ACCOUNT_UI = "accountUi"

    /**
     * Registration lifetime (seconds) for push-relay accounts. Once the
     * process is stopped the app cannot refresh its registration, so with
     * Linphone's default 3600 the PBX drops the contact after an hour and
     * push calls stop. Same value as iOS. The PBX must accept it (FreePBX:
     * extension > Advanced > Maximum Expiration, default 7200).
     */
    const val PUSH_REGISTER_EXPIRES = 604800

    lateinit var context: Context
        private set
    var core: Core? = null
        private set
    private val main = Handler(Looper.getMainLooper())

    /** The call shown in the UI and the notification (MVP: one call at a time). */
    var currentCall: Call? = null
        private set
    var speakerOn = false
        private set

    /** Sends events to Flutter (set by PhoneBridge). Safe to be null. */
    var eventSink: ((Map<String, Any?>) -> Unit)? = null

    /** Told whether a call is in progress, to show the app over the lock screen. */
    var callUiListener: ((Boolean) -> Unit)? = null

    private var proximityLock: PowerManager.WakeLock? = null

    val sdkVersion: String
        get() {
            // String resource shipped in the Linphone SDK AAR.
            val id = context.resources.getIdentifier("linphone_sdk_version", "string", context.packageName)
            return if (id != 0) context.getString(id) else ""
        }

    val pushProvider: String
        get() = core?.pushNotificationConfig?.provider ?: "fcm"

    private val listener = object : CoreListenerStub() {
        override fun onCallStateChanged(core: Core, call: Call, state: Call.State?, message: String) {
            onCallState(call, state ?: call.state, message)
        }

        override fun onCallLogUpdated(core: Core, callLog: CallLog) {
            emitCallLogsChanged()
        }

        override fun onAccountRegistrationStateChanged(
            core: Core,
            account: Account,
            state: RegistrationState?,
            message: String,
        ) {
            onRegistrationChanged(account, state ?: account.state, message)
        }
    }

    // region Start

    fun start(appContext: Context) {
        if (core != null) return
        context = appContext.applicationContext
        val factory = Factory.instance()
        factory.enableLogcatLogs(true)
        factory.loggingService.setLogLevel(if (isDebuggable()) LogLevel.Message else LogLevel.Warning)

        // A config file is required so that the account survives app restarts
        // (push wake from killed state).
        val config = "${context.filesDir.absolutePath}/validphonerc"
        val c = try {
            factory.createCore(config, null, context)
        } catch (e: Exception) {
            Log.e(TAG, "createCore failed", e)
            return
        }
        c.isAutoIterateEnabled = true
        c.isPushNotificationEnabled = true
        c.isVibrationOnIncomingCallEnabled = true
        // Offer SRTP but still accept plain RTP (works with PBXes either way).
        c.mediaEncryption = MediaEncryption.SRTP
        c.isMediaEncryptionMandatory = false
        c.setUserAgent("ValidPhone", appVersionName())
        c.addListener(listener)
        core = c
        CallNotifications.createChannels(context)
        c.start()
        upgradePushAccountExpiry(c)
    }

    /** Accounts saved by an earlier build still use the 3600 s default: raise them. */
    private fun upgradePushAccountExpiry(c: Core) {
        for (account in c.accountList) {
            val params = account.params
            if (!params.pushNotificationAllowed || params.expires >= PUSH_REGISTER_EXPIRES) continue
            val newParams = params.clone()
            newParams.expires = PUSH_REGISTER_EXPIRES
            account.params = newParams
            Log.i(TAG, "push account expiry raised to $PUSH_REGISTER_EXPIRES s")
        }
    }

    /** Back on screen: re-register at once so the status and outgoing calls work immediately. */
    fun onForeground() {
        val c = core ?: return
        if (c.defaultAccount == null) return
        c.refreshRegisters()
        emitRegistration()
    }

    private fun isDebuggable(): Boolean =
        (context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    fun appVersionName(): String = try {
        context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: "0"
    } catch (e: Exception) {
        "0"
    }

    fun appVersionCode(): Long = try {
        context.packageManager.getPackageInfo(context.packageName, 0).longVersionCode
    } catch (e: Exception) {
        0
    }

    private fun requireCore(): Core = core ?: throw PhoneException("電話エンジンを起動できませんでした")

    // endregion

    // region Account

    fun saveAccount(s: AccountSettings) {
        if (s.username.isEmpty() || s.domain.isEmpty()) throw PhoneException("ユーザー名とドメインは必須です")
        val core = requireCore()
        removeAccount()

        val factory = Factory.instance()
        val host = s.domain.split(":").first()
        val authInfo = factory.createAuthInfo(
            s.username, s.authUserId.ifEmpty { null }, s.password, null, null, host,
        )

        val params = core.createAccountParams()
        val identity = factory.createAddress("sip:${s.username}@${s.domain}")
            ?: throw PhoneException("ユーザー名またはドメインが正しくありません")
        if (s.displayName.isNotEmpty()) identity.displayName = s.displayName
        params.identityAddress = identity

        if (s.usePushProxy) {
            // Same layout as iOS: our Flexisip proxy is the server/outbound
            // proxy (TCP), which forwards to the customer's PBX.
            val proxy = factory.createAddress("sip:${s.proxyAddress}")
                ?: throw PhoneException("プッシュ中継サーバーのアドレスが正しくありません")
            proxy.transport = TransportType.Tcp
            params.serverAddress = proxy
            params.isOutboundProxyEnabled = true
            params.pushNotificationAllowed = true
            params.expires = PUSH_REGISTER_EXPIRES
        } else {
            // Direct registration to the PBX. No push: incoming calls only
            // while the app is running.
            val server = factory.createAddress("sip:${s.domain}")
                ?: throw PhoneException("ドメインが正しくありません")
            server.transport = transport(s.transport)
            params.serverAddress = server
            params.isOutboundProxyEnabled = false
            params.pushNotificationAllowed = false
        }
        params.isRegisterEnabled = true

        val account = core.createAccount(params)
        core.addAuthInfo(authInfo)
        core.addAccount(account)
        core.defaultAccount = account
        saveUiSettings(s)
    }

    /** Re-enter the password after an authentication failure. */
    fun updatePassword(password: String) {
        val core = core ?: return
        val account = core.defaultAccount ?: return
        val identity = account.params.identityAddress ?: return
        val username = identity.username ?: ""
        val domain = identity.domain ?: ""
        val existing = core.findAuthInfo(null, username, domain)
        val userid = existing?.userid
        if (existing != null) core.removeAuthInfo(existing)
        core.addAuthInfo(Factory.instance().createAuthInfo(username, userid, password, null, null, domain))
        account.refreshRegister()
    }

    fun removeAccount() {
        val core = core ?: return
        for (account in core.accountList) core.removeAccount(account)
        core.clearAccounts()
        core.clearAllAuthInfo()
        prefs().edit().remove(KEY_ACCOUNT_UI).apply()
    }

    /** Settings shown in the account screen (password excluded). */
    fun accountInfo(): Map<String, Any?>? {
        val core = core ?: return null
        val account = core.defaultAccount ?: return null
        val json = prefs().getString(KEY_ACCOUNT_UI, null) ?: return null
        val o = JSONObject(json)
        return mapOf(
            "username" to o.optString("username"),
            "domain" to o.optString("domain"),
            "authUserId" to o.optString("authUserId"),
            "displayName" to o.optString("displayName"),
            "transport" to o.optString("transport", "udp"),
            "usePushProxy" to o.optBoolean("usePushProxy", false),
            "proxyAddress" to o.optString("proxyAddress"),
            "registration" to registrationString(account.state),
            "push" to pushStatus(),
        )
    }

    private fun saveUiSettings(s: AccountSettings) {
        val o = JSONObject()
            .put("username", s.username)
            .put("domain", s.domain)
            .put("authUserId", s.authUserId)
            .put("displayName", s.displayName)
            .put("transport", s.transport)
            .put("usePushProxy", s.usePushProxy)
            .put("proxyAddress", s.proxyAddress)
        prefs().edit().putString(KEY_ACCOUNT_UI, o.toString()).apply()
    }

    private fun prefs() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun transport(s: String): TransportType = when (s) {
        "tcp" -> TransportType.Tcp
        "tls" -> TransportType.Tls
        else -> TransportType.Udp
    }

    private fun onRegistrationChanged(account: Account, state: RegistrationState, message: String) {
        Log.i(TAG, "registration $state: $message contact=${account.contactAddress?.asStringUriOnly()} push=${pushStatus()}")
        val event = mutableMapOf<String, Any?>(
            "type" to "registration",
            "state" to registrationString(state),
            "message" to message,
            "push" to pushStatus(),
        )
        if (state == RegistrationState.Failed) {
            val error = account.errorInfo
            if (error != null && (error.protocolCode == 401 || error.protocolCode == 403 ||
                    error.reason == Reason.Unauthorized || error.reason == Reason.Forbidden)
            ) {
                event["authFailed"] = true
            }
        }
        emit(event)
    }

    private fun emitRegistration() {
        val account = core?.defaultAccount ?: return
        emit(mapOf("type" to "registration", "state" to registrationString(account.state), "message" to "", "push" to pushStatus()))
    }

    /**
     * Whether a closed app can ring, shown on the home screen.
     * - "off": push relay disabled (rings only while the app is running)
     * - "noToken": no FCM token yet (google-services.json missing, or Google Play services unavailable)
     * - "pending": token present, waiting for the REGISTER that carries it
     * - "ready": registered through the relay with pn-prid / pn-provider / pn-param
     */
    fun pushStatus(): String {
        val core = core ?: return "none"
        val account = core.defaultAccount ?: return "none"
        val params = account.params
        if (!params.pushNotificationAllowed) return "off"
        val contact = account.contactAddress
        if (account.state == RegistrationState.Ok && contact != null &&
            contact.hasUriParam("pn-prid") && !contact.getUriParam("pn-prid").isNullOrEmpty()
        ) {
            return "ready"
        }
        val token = params.pushNotificationConfig?.prid ?: core.pushNotificationConfig?.prid
        if (!core.isPushNotificationAvailable || token.isNullOrEmpty()) return "noToken"
        // On Android the contact the SDK reports does not always carry the
        // pn-* parameters even though the REGISTER sent them (FreePBX shows
        // the contact through Flexisip and push calls arrive). Registered
        // through the relay with an FCM token is therefore treated as ready.
        if (account.state == RegistrationState.Ok) return "ready"
        return "pending"
    }

    private fun registrationString(s: RegistrationState?): String = when (s) {
        RegistrationState.Ok -> "ok"
        RegistrationState.Progress, RegistrationState.Refreshing -> "progress"
        RegistrationState.Failed -> "failed"
        RegistrationState.Cleared -> "cleared"
        else -> "none"
    }

    // endregion

    // region Call history

    /** Call history for the history tab, newest first. Linphone keeps it in its own database. */
    fun callLogs(limit: Int = 300): List<Map<String, Any?>> {
        val core = core ?: return emptyList()
        val logs = core.callLogs.sortedByDescending { it.startDate }
        // Outgoing calls usually carry no display name: reuse the name seen
        // on another call with the same extension.
        val names = mutableMapOf<String, String>()
        for (log in logs) {
            val a = log.remoteAddress
            val user = a.username ?: continue
            val name = a.displayName
            if (!name.isNullOrEmpty() && !names.containsKey(user)) names[user] = name
        }
        return logs.take(limit).map { log ->
            val a = log.remoteAddress
            val user = a.username ?: ""
            val name = a.displayName?.takeIf { it.isNotEmpty() } ?: names[user] ?: ""
            mapOf(
                "id" to (log.callId ?: ""),
                "direction" to if (log.dir == Call.Dir.Outgoing) "outgoing" else "incoming",
                "status" to callLogStatus(log),
                "remote" to user,
                "remoteName" to name,
                "remoteUri" to a.asStringUriOnly(),
                "startMs" to log.startDate * 1000L,
                "duration" to log.duration,
            )
        }
    }

    private fun callLogStatus(log: CallLog): String = when (log.status) {
        Call.Status.Success -> "answered"
        Call.Status.Missed -> "missed"
        // An incoming call the caller gave up on before we answered is a missed call.
        Call.Status.Aborted, Call.Status.EarlyAborted -> if (log.dir == Call.Dir.Incoming) "missed" else "canceled"
        Call.Status.Declined, Call.Status.DeclinedElsewhere -> "declined"
        Call.Status.AcceptedElsewhere -> "answeredElsewhere"
        else -> "answered"
    }

    val missedCallsCount: Int get() = core?.missedCallsCount ?: 0

    fun resetMissedCalls() {
        core?.resetMissedCallsCount()
        CallNotifications.cancelMissed(context)
        emitCallLogsChanged()
    }

    fun deleteCallLog(id: String) {
        val core = core ?: return
        if (id.isEmpty()) return
        val log = core.findCallLogFromCallId(id) ?: return
        core.removeCallLog(log)
        emitCallLogsChanged()
    }

    fun clearCallLogs() {
        val core = core ?: return
        core.clearCallLogs()
        core.resetMissedCallsCount()
        CallNotifications.cancelMissed(context)
        emitCallLogsChanged()
    }

    private fun emitCallLogsChanged() {
        emit(mapOf("type" to "callLogs", "missed" to missedCallsCount))
    }

    // endregion

    // region Calls

    fun call(number: String) {
        if (currentCall != null) throw PhoneException("通話中です")
        val core = requireCore()
        val domain = core.defaultAccount?.params?.identityAddress?.domain
            ?: throw PhoneException("アカウントが未設定です")
        val target = if (number.contains("@")) number else "$number@$domain"
        val address = core.interpretUrl("sip:$target", false) ?: throw PhoneException("宛先が正しくありません")
        val call = core.inviteAddress(address) ?: throw PhoneException("発信できませんでした")
        currentCall = call
        CallService.update(context)
    }

    fun answer() {
        val call = currentCall ?: return
        try {
            // A call pushed before its INVITE arrived is answered by Linphone once it arrives.
            call.accept()
        } catch (e: Exception) {
            Log.e(TAG, "accept failed", e)
        }
    }

    fun hangUp() {
        val call = currentCall ?: core?.currentCall ?: return
        when (call.state) {
            Call.State.End, Call.State.Released, Call.State.Error -> return
            Call.State.IncomingReceived, Call.State.PushIncomingReceived, Call.State.IncomingEarlyMedia ->
                call.decline(Reason.Declined)
            else -> call.terminate()
        }
    }

    fun setMuted(muted: Boolean) {
        core?.isMicEnabled = !muted
        emitCall()
    }

    fun setHeld(held: Boolean) {
        val call = currentCall ?: return
        if (held) call.pause() else call.resume()
    }

    fun setSpeaker(on: Boolean) {
        speakerOn = on
        applyAudioRoute()
        updateProximity()
        emitCall()
        CallService.update(context)
    }

    private fun applyAudioRoute() {
        val core = core ?: return
        val call = currentCall ?: return
        val devices = core.audioDevices.filter { it.hasCapability(AudioDevice.Capabilities.CapabilityPlay) }
        val order = if (speakerOn) {
            listOf(AudioDevice.Type.Speaker)
        } else {
            // Speaker off: a connected headset first, otherwise the earpiece.
            listOf(
                AudioDevice.Type.Bluetooth, AudioDevice.Type.HearingAid, AudioDevice.Type.Headset,
                AudioDevice.Type.Headphones, AudioDevice.Type.Earpiece,
            )
        }
        val device = order.firstNotNullOfOrNull { t -> devices.firstOrNull { it.type == t } } ?: return
        call.outputAudioDevice = device
    }

    fun sendDtmf(digit: String) {
        val c = digit.firstOrNull() ?: return
        currentCall?.sendDtmf(c)
    }

    private fun onCallState(call: Call, state: Call.State, message: String) {
        Log.i(TAG, "call $state: $message")
        when (state) {
            Call.State.PushIncomingReceived -> {
                // App woken by push: the INVITE has not arrived yet.
                if (currentCall == null) {
                    currentCall = call
                    CallService.update(context)
                }
            }
            Call.State.IncomingReceived -> {
                if (currentCall == null || currentCall === call ||
                    currentCall?.state == Call.State.PushIncomingReceived
                ) {
                    currentCall = call
                    CallService.update(context)
                } else {
                    // MVP: a second call while busy is declined.
                    call.decline(Reason.Busy)
                    return
                }
            }
            Call.State.Connected -> {
                if (call === currentCall) {
                    applyAudioRoute()
                    CallService.update(context)
                }
            }
            Call.State.StreamsRunning, Call.State.Paused, Call.State.PausedByRemote -> {
                if (call === currentCall) CallService.update(context)
            }
            Call.State.End, Call.State.Error, Call.State.Released -> {
                if (call === currentCall || currentCall == null) {
                    currentCall = null
                    speakerOn = false
                    CallService.stop(context)
                }
                if (state == Call.State.Released && call.dir == Call.Dir.Incoming &&
                    callLogStatus(call.callLog) == "missed"
                ) {
                    CallNotifications.showMissed(context, call.remoteAddress.displayName ?: call.remoteAddress.username ?: "")
                }
            }
            else -> {}
        }
        updateProximity()
        callUiListener?.invoke(currentCall != null)
        if (call === currentCall || state == Call.State.Released || state == Call.State.End) {
            emitCall(call, state, message)
        }
    }

    /** Turn the screen off near the ear during a call on the earpiece (CallKit does this on iOS). */
    private fun updateProximity() {
        val active = currentCall?.let { callStateString(it.state) in setOf("active", "outgoing", "held") } ?: false
        val want = active && !speakerOn
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        if (want) {
            if (proximityLock == null && pm.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) {
                proximityLock = pm.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "ValidPhone:proximity")
                    .also { it.acquire(4 * 60 * 60 * 1000L) }
            }
        } else {
            proximityLock?.let { if (it.isHeld) it.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY) }
            proximityLock = null
        }
    }

    fun callInfo(): Map<String, Any?> {
        val call = currentCall ?: return mapOf("type" to "call", "state" to "idle")
        return callEvent(call, call.state, "")
    }

    private fun emitCall(call: Call? = null, state: Call.State? = null, message: String = "") {
        val c = call ?: currentCall
        if (c == null) {
            emit(mapOf("type" to "call", "state" to "idle"))
            return
        }
        emit(callEvent(c, state ?: c.state, message))
    }

    fun callStateString(state: Call.State?): String = when (state) {
        Call.State.IncomingReceived, Call.State.PushIncomingReceived, Call.State.IncomingEarlyMedia -> "incoming"
        Call.State.OutgoingInit, Call.State.OutgoingProgress, Call.State.OutgoingRinging, Call.State.OutgoingEarlyMedia -> "outgoing"
        Call.State.Connected, Call.State.StreamsRunning, Call.State.Updating, Call.State.UpdatedByRemote, Call.State.Resuming -> "active"
        Call.State.Paused, Call.State.Pausing -> "held"
        Call.State.PausedByRemote -> "heldByRemote"
        Call.State.End, Call.State.Released, Call.State.Error -> "ended"
        else -> "active"
    }

    private fun callEvent(call: Call, state: Call.State, message: String): Map<String, Any?> = mapOf(
        "type" to "call",
        "state" to callStateString(state),
        "remote" to (call.remoteAddress.username ?: ""),
        "remoteName" to (call.remoteAddress.displayName ?: ""),
        "direction" to if (call.dir == Call.Dir.Outgoing) "outgoing" else "incoming",
        "muted" to !(core?.isMicEnabled ?: true),
        "speaker" to speakerOn,
        "duration" to call.duration,
        "message" to message,
    )

    fun emit(event: Map<String, Any?>) {
        main.post { eventSink?.invoke(event) }
    }

    // endregion
}
