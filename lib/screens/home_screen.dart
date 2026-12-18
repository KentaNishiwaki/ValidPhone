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

import '../phone/phone_service.dart';
import 'account_screen.dart';
import 'dialpad.dart';
import 'history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.phone});

  final PhoneService phone;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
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
    // Missed calls that arrive while the history tab is open count as seen.
    if (_tab == 1 && widget.phone.missedCalls > 0) widget.phone.resetMissedCalls();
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

  void _onTab(int i) {
    setState(() => _tab = i);
    if (i == 1) widget.phone.resetMissedCalls();
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('履歴をすべて削除'),
        content: const Text('この端末の通話履歴をすべて削除します。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('キャンセル')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('削除')),
        ],
      ),
    );
    if (ok == true) await widget.phone.clearCallLogs();
  }

  /// Call back from the history tab: dial right away.
  Future<void> _callBack(String number) async {
    try {
      await widget.phone.dial(number);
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
        title: Text(_tab == 0 ? 'ValidPhone' : '履歴'),
        actions: [
          if (_tab == 1 && p.callLogs.isNotEmpty)
            IconButton(icon: const Icon(Icons.delete_sweep_outlined), tooltip: '履歴をすべて削除', onPressed: _confirmClear),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'アカウント',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountScreen(phone: p))),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _RegistrationBanner(phone: p),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  DialTab(phone: p),
                  HistoryTab(phone: p, onCall: _callBack),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _onTab,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dialpad), label: 'ダイアル'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: p.missedCalls > 0,
              label: Text('${p.missedCalls}'),
              child: const Icon(Icons.history),
            ),
            label: '履歴',
          ),
        ],
      ),
    );
  }
}

/// The dial pad (unchanged from the previous single-screen layout).
class DialTab extends StatefulWidget {
  const DialTab({super.key, required this.phone});

  final PhoneService phone;

  @override
  State<DialTab> createState() => _DialTabState();
}

class _DialTabState extends State<DialTab> {
  String _number = '';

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
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          // Shrink the keypad on short screens (small iPhones, iPad landscape
          // split view) so that the number, keypad and call button all fit.
          final keypadWidth = ((box.maxHeight - 180) / (4 / 4.5)).clamp(200.0, 360.0);
          return Column(
            children: [
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _number.isEmpty ? '番号を入力' : _number,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(color: _number.isEmpty ? Colors.grey : null),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              Dialpad(maxWidth: keypadWidth, onDigit: (d) => setState(() => _number += d)),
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
          );
        },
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
                    child: Text(push.$3, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
