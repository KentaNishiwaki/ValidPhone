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
