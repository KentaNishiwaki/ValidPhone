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
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:validphone/main.dart';
import 'package:validphone/phone/phone_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows account setup when no account is configured', (tester) async {
    const methods = MethodChannel('jp.validcode.validphone/phone');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(methods, (call) async => null);
    const events = MethodChannel('jp.validcode.validphone/phone_events');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(events, (call) async => null);

    final phone = PhoneService();
    await phone.init();
    await tester.pumpWidget(ValidPhoneApp(phone: phone));
    await tester.pumpAndSettle();

    expect(find.text('アカウント設定'), findsOneWidget);
    expect(find.text('保存して接続'), findsOneWidget);

    // The push relay follows the SIP server as "<host>:5070" until edited.
    // Push relay is off by default for new accounts (it needs a Flexisip server).
    expect(find.widgetWithText(TextFormField, 'プッシュ中継サーバー'), findsNothing);
    await tester.tap(find.text('アプリを閉じていても着信する'));
    await tester.pump();
    final domainField = find.widgetWithText(TextFormField, 'SIPサーバー(ドメイン)');
    await tester.enterText(domainField, 'pbx.example.jp');
    await tester.pump();
    expect(find.text('pbx.example.jp:5070'), findsOneWidget);
    final proxyField = find.widgetWithText(TextFormField, 'プッシュ中継サーバー');
    await tester.enterText(proxyField, 'relay.example.jp:5070');
    await tester.enterText(domainField, 'pbx2.example.jp');
    await tester.pump();
    expect(find.text('relay.example.jp:5070'), findsOneWidget);
  });
}
