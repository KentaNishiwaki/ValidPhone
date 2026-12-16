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

import 'package:flutter/material.dart';

import 'licenses.dart';
import 'phone/phone_service.dart';
import 'screens/account_screen.dart';
import 'screens/call_screen.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  OpenSource.register();
  final phone = PhoneService();
  phone.init();
  runApp(ValidPhoneApp(phone: phone));
}

class ValidPhoneApp extends StatelessWidget {
  const ValidPhoneApp({super.key, required this.phone});

  final PhoneService phone;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ValidPhone',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: ListenableBuilder(
        listenable: phone,
        builder: (context, _) {
          if (!phone.loaded) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (phone.call.state != 'idle') return CallScreen(phone: phone);
          if (phone.account == null) return AccountScreen(phone: phone, isFirstSetup: true);
          return HomeScreen(phone: phone);
        },
      ),
    );
  }
}
