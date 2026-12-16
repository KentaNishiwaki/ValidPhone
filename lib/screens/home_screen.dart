import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../phone/phone_service.dart';
import 'account_screen.dart';
import 'dialpad.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.phone});

  final PhoneService phone;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _number = '';
  bool _askingPassword = false;

  @override
  void initState() {
    super.initState();
    widget.phone.addListener(_onPhoneChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPhoneChanged());
  }

  @override
  void dispose() {
    widget.phone.removeListener(_onPhoneChanged);
    super.dispose();
  }

  void _onPhoneChanged() {
    if (widget.phone.authFailed && !_askingPassword && mounted) _askPassword();
  }

  /// Authentication failed: let the user re-enter the password.
  Future<void> _askPassword() async {
    _askingPassword = true;
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('認証に失敗しました'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.phone.account?.username ?? ''}@${widget.phone.account?.domain ?? ''} のパスワードを入力してください。'),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'パスワード'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('あとで')),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('再接続')),
        ],
      ),
    );
    if (password != null && password.isNotEmpty) {
      await widget.phone.updatePassword(password);
    } else {
      widget.phone.authFailed = false;
    }
    _askingPassword = false;
  }

  Future<void> _dial() async {
    if (_number.isEmpty) return;
    try {
      await widget.phone.dial(_number);
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? '発信できませんでした')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.phone;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ValidPhone'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'アカウント',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => AccountScreen(phone: p)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _RegistrationBanner(phone: p),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _number.isEmpty ? '番号を入力' : _number,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: _number.isEmpty ? Colors.grey : null,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            Dialpad(onDigit: (d) => setState(() => _number += d)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  const SizedBox(width: 56),
                  FloatingActionButton.large(
                    heroTag: 'dial',
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    onPressed: p.regState == RegState.ok ? _dial : null,
                    child: const Icon(Icons.call),
                  ),
                  SizedBox(
                    width: 56,
                    child: IconButton(
                      icon: const Icon(Icons.backspace_outlined),
                      onPressed: _number.isEmpty
                          ? null
                          : () => setState(() => _number = _number.substring(0, _number.length - 1)),
                      onLongPress: () => setState(() => _number = ''),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegistrationBanner extends StatelessWidget {
  const _RegistrationBanner({required this.phone});

  final PhoneService phone;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (phone.regState) {
      RegState.ok => (Colors.green, '接続済み'),
      RegState.progress => (Colors.orange, '接続中…'),
      RegState.failed => (Colors.red, '接続できません${phone.regMessage.isEmpty ? '' : '(${phone.regMessage})'}'),
      _ => (Colors.grey, '未接続'),
    };
    final a = phone.account;
    final push = switch (phone.pushState) {
      PushState.ready => (Icons.notifications_active, Colors.green, '閉じていても着信: 準備OK'),
      PushState.pending => (Icons.notifications_paused, Colors.orange, '閉じていても着信: 登録中…'),
      PushState.noToken => (Icons.notifications_off, Colors.red, '閉じていても着信: プッシュ未取得(通知の許可・署名を確認)'),
      PushState.off => (Icons.notifications_off, Colors.grey, '閉じていても着信: オフ(アプリ表示中のみ着信)'),
      PushState.none => null,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: color.withValues(alpha: 0.12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text('${a?.username ?? ''}@${a?.domain ?? ''}  $text', overflow: TextOverflow.ellipsis)),
            ],
          ),
          if (push != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(push.$1, size: 14, color: push.$2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(push.$3,
                        style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
