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

package jp.validcode.validphone

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import jp.validcode.validphone.phone.CallNotifications
import jp.validcode.validphone.phone.PhoneBridge
import jp.validcode.validphone.phone.PhoneManager

class MainActivity : FlutterActivity() {
    private val bridge = PhoneBridge()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge.attach(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        PhoneManager.start(this)
        // Show over the lock screen while a call rings or is in progress.
        showOverLockScreen(PhoneManager.currentCall != null)
        PhoneManager.callUiListener = { active -> showOverLockScreen(active) }
        super.onCreate(savedInstanceState)
        handleIntent(intent)
        requestPermissionsIfNeeded()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        PhoneManager.onForeground()
    }

    override fun onDestroy() {
        PhoneManager.callUiListener = null
        super.onDestroy()
    }

    private fun handleIntent(intent: Intent?) {
        when (intent?.action) {
            CallNotifications.ACTION_ANSWER -> {
                showOverLockScreen(true)
                PhoneManager.answer()
            }
            CallNotifications.ACTION_SHOW_CALL -> showOverLockScreen(PhoneManager.currentCall != null)
            CallNotifications.ACTION_SHOW_HISTORY -> CallNotifications.cancelMissed(this)
        }
    }

    private fun showOverLockScreen(on: Boolean) {
        setShowWhenLocked(on)
        setTurnScreenOn(on)
    }

    /** Microphone for calls, notifications for incoming calls, Bluetooth for headsets. */
    private fun requestPermissionsIfNeeded() {
        val wanted = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) wanted += Manifest.permission.POST_NOTIFICATIONS
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) wanted += Manifest.permission.BLUETOOTH_CONNECT
        val missing = wanted.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), 1)
    }
}
