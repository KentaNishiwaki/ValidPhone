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

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Method/Event channels between Flutter (UI) and PhoneManager (native). Same API as iOS. */
class PhoneBridge : EventChannel.StreamHandler {
    companion object {
        const val METHOD_CHANNEL = "jp.validcode.validphone/phone"
        const val EVENT_CHANNEL = "jp.validcode.validphone/phone_events"
    }

    private var methods: MethodChannel? = null
    private var events: EventChannel? = null

    fun attach(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(::handle) }
        events = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }
    }

    fun detach() {
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        PhoneManager.eventSink = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val phone = PhoneManager
        val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
        try {
            when (call.method) {
                "getAccount" -> result.success(phone.accountInfo())
                "saveAccount" -> {
                    phone.saveAccount(AccountSettings.fromMap(args))
                    result.success(null)
                }
                "updatePassword" -> {
                    phone.updatePassword(args["password"] as? String ?: "")
                    result.success(null)
                }
                "removeAccount" -> {
                    phone.removeAccount()
                    result.success(null)
                }
                "getCall" -> result.success(phone.callInfo())
                "call" -> {
                    phone.call(args["number"] as? String ?: "")
                    result.success(null)
                }
                "hangUp" -> { phone.hangUp(); result.success(null) }
                "answer" -> { phone.answer(); result.success(null) }
                "setMuted" -> { phone.setMuted(args["muted"] as? Boolean ?: false); result.success(null) }
                "setHeld" -> { phone.setHeld(args["held"] as? Boolean ?: false); result.success(null) }
                "setSpeaker" -> { phone.setSpeaker(args["on"] as? Boolean ?: false); result.success(null) }
                "sendDtmf" -> { phone.sendDtmf(args["digit"] as? String ?: ""); result.success(null) }
                "getCallLogs" -> result.success(mapOf("logs" to phone.callLogs(), "missed" to phone.missedCallsCount))
                "deleteCallLog" -> { phone.deleteCallLog(args["id"] as? String ?: ""); result.success(null) }
                "clearCallLogs" -> { phone.clearCallLogs(); result.success(null) }
                "resetMissedCalls" -> { phone.resetMissedCalls(); result.success(null) }
                "getVersion" -> result.success(
                    mapOf(
                        "sdk" to phone.sdkVersion,
                        "push" to phone.pushProvider,
                        "app" to "${phone.appVersionName()} (${phone.appVersionCode()})",
                    ),
                )
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("error", e.message ?: e.toString(), null)
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        PhoneManager.eventSink = { sink.success(it) }
    }

    override fun onCancel(arguments: Any?) {
        PhoneManager.eventSink = null
    }
}
