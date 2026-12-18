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
import 'package:validphone/screens/history_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('history tab lists calls with direction, name and time', (tester) async {
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day, 9, 5);
    final calls = <String>[];
    const methods = MethodChannel('jp.validcode.validphone/phone');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'getAccount':
          return {'username': '1050', 'domain': 'pbx.validcode.jp', 'registration': 'ok', 'push': 'ready'};
        case 'getCallLogs':
          return {
            'missed': 1,
            'logs': [
              {'id': 'a', 'direction': 'incoming', 'status': 'missed', 'remote': '1001', 'remoteName': '受付',
               'startMs': at.millisecondsSinceEpoch, 'duration': 0},
              {'id': 'b', 'direction': 'outgoing', 'status': 'answered', 'remote': '1051', 'remoteName': '',
               'startMs': at.subtract(const Duration(days: 1)).millisecondsSinceEpoch, 'duration': 192},
            ],
          };
      }
      return null;
    });
    const events = MethodChannel('jp.validcode.validphone/phone_events');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(events, (call) async => null);

    final phone = PhoneService();
    await phone.init();
    await tester.pumpWidget(ValidPhoneApp(phone: phone));
    await tester.pumpAndSettle();

    expect(find.text('ダイアル'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // missed badge / dial pad

    await tester.tap(find.text('履歴'));
    await tester.pumpAndSettle();

    expect(find.text('受付'), findsOneWidget);
    expect(find.text('内線 1001 · 不在着信'), findsOneWidget);
    expect(find.text('09:05'), findsWidgets);
    expect(find.text('今日'), findsOneWidget);
    expect(find.text('昨日'), findsOneWidget);
    expect(find.text('発信 · 3分12秒'), findsOneWidget);
    expect(calls, contains('resetMissedCalls'));

    await tester.tap(find.widgetWithText(ChoiceChip, '不在着信'));
    await tester.pumpAndSettle();
    expect(find.text('1051'), findsNothing);
  });

  test('formatDuration', () {
    expect(formatDuration(const Duration(seconds: 45)), '45秒');
    expect(formatDuration(const Duration(seconds: 192)), '3分12秒');
    expect(formatDuration(const Duration(minutes: 62)), '1時間02分');
  });
}
