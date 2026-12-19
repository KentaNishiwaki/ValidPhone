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

import android.app.Application
import jp.validcode.validphone.phone.PhoneManager

/**
 * Starts Linphone before any screen: an FCM push that wakes the killed app
 * only creates the process (no activity), and the call must still be received.
 */
class ValidPhoneApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        PhoneManager.start(this)
    }
}
