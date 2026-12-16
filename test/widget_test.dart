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
  });
}
