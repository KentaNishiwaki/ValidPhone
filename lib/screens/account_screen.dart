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
import 'contact_card.dart';

/// SIP account setup. Works with any PBX; optionally registers through
/// Valid Code's push proxy so that calls ring while the app is closed.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.phone, this.isFirstSetup = false});

  final PhoneService phone;
  final bool isFirstSetup;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _form = GlobalKey<FormState>();
  late final AccountSettings _s;
  late final TextEditingController _user, _pass, _domain, _authId, _name, _proxy;
  bool _showAdvanced = false;
  bool _saving = false;
  bool _hidePassword = true;

  /// The relay field follows the SIP server (`<host>:5070`) until the user edits it.
  bool _proxyEdited = false;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    final a = widget.phone.account;
    _s = a == null
        ? AccountSettings()
        : AccountSettings(
            username: a.username,
            domain: a.domain,
            authUserId: a.authUserId,
            displayName: a.displayName,
            transport: a.transport,
            usePushProxy: a.usePushProxy,
            proxyAddress: a.proxyAddress,
          );
    _user = TextEditingController(text: _s.username);
    _pass = TextEditingController();
    _domain = TextEditingController(text: _s.domain);
    _authId = TextEditingController(text: _s.authUserId);
    _name = TextEditingController(text: _s.displayName);
    _proxy = TextEditingController(
      text: _s.proxyAddress.isEmpty ? AccountSettings.defaultProxyFor(_s.domain) : _s.proxyAddress,
    );
    _proxyEdited = _proxy.text.isNotEmpty && _proxy.text != AccountSettings.defaultProxyFor(_s.domain);
    _domain.addListener(_syncProxy);
    widget.phone.version().then((v) {
      if (mounted && v != null) setState(() => _appVersion = v['app'] as String? ?? '');
    }).catchError((_) {});
  }

  void _syncProxy() {
    if (_proxyEdited) return;
    final v = AccountSettings.defaultProxyFor(_domain.text);
    if (_proxy.text != v) _proxy.text = v;
  }

  @override
  void dispose() {
    for (final c in [_user, _pass, _domain, _authId, _name, _proxy]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    _s
      ..username = _user.text.trim()
      ..password = _pass.text
      ..domain = _domain.text.trim()
      ..authUserId = _authId.text.trim()
      ..displayName = _name.text.trim()
      ..proxyAddress = _proxy.text.trim().isEmpty ? AccountSettings.defaultProxyFor(_domain.text) : _proxy.text.trim();
    try {
      await widget.phone.saveAccount(_s);
      if (mounted && !widget.isFirstSetup) Navigator.of(context).pop();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? '保存できませんでした')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('アカウントを削除'),
        content: const Text('この端末からアカウント設定を削除します。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('キャンセル')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('削除')),
        ],
      ),
    );
    if (ok == true) {
      await widget.phone.removeAccount();
      if (mounted) Navigator.of(context).pop();
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? '入力してください' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.isFirstSetup ? 'アカウント設定' : 'アカウント編集')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.isFirstSetup)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text('お使いのPBX(IP-PBX、クラウドPBXなど)の内線情報を入力してください。'),
                ),
              TextFormField(
                controller: _user,
                decoration: const InputDecoration(labelText: 'ユーザー名(内線番号)', hintText: '1050'),
                autocorrect: false,
                validator: _required,
              ),
              TextFormField(
                controller: _pass,
                decoration: InputDecoration(
                  labelText: 'パスワード',
                  helperText: widget.isFirstSetup ? null : '変更しない場合も再入力してください',
                  suffixIcon: IconButton(
                    icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _hidePassword = !_hidePassword),
                  ),
                ),
                obscureText: _hidePassword,
                autocorrect: false,
                validator: _required,
              ),
              TextFormField(
                controller: _domain,
                decoration: const InputDecoration(labelText: 'SIPサーバー(ドメイン)', hintText: 'pbx.example.jp'),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: _required,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('アプリを閉じていても着信する'),
                subtitle: const Text('プッシュ中継サーバー(Flexisip)経由で接続します'),
                value: _s.usePushProxy,
                onChanged: (v) => setState(() => _s.usePushProxy = v),
              ),
              if (_s.usePushProxy)
                TextFormField(
                  controller: _proxy,
                  decoration: const InputDecoration(
                    labelText: 'プッシュ中継サーバー',
                    hintText: '例: pbx.validcode.jp:5070',
                    helperText: '通常は「SIPサーバー:5070」。別のサーバーの場合は変更してください',
                  ),
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: (v) => _proxyEdited = v.trim().isNotEmpty,
                ),
              if (!_s.usePushProxy)
                DropdownButtonFormField<String>(
                  initialValue: _s.transport,
                  decoration: const InputDecoration(labelText: '通信方式'),
                  items: const [
                    DropdownMenuItem(value: 'udp', child: Text('UDP')),
                    DropdownMenuItem(value: 'tcp', child: Text('TCP')),
                    DropdownMenuItem(value: 'tls', child: Text('TLS(暗号化)')),
                  ],
                  onChanged: (v) => setState(() => _s.transport = v ?? 'udp'),
                ),
              TextButton(
                onPressed: () => setState(() => _showAdvanced = !_showAdvanced),
                child: Text(_showAdvanced ? '詳細設定を閉じる' : '詳細設定'),
              ),
              if (_showAdvanced) ...[
                TextFormField(
                  controller: _authId,
                  decoration: const InputDecoration(labelText: '認証ID(ユーザー名と異なる場合)'),
                  autocorrect: false,
                ),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '表示名'),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving ? const Text('保存中…') : const Text('保存して接続'),
              ),
              if (!widget.isFirstSetup) ...[
                const SizedBox(height: 8),
                TextButton(onPressed: _remove, child: const Text('アカウントを削除')),
              ],
              const SizedBox(height: 24),
              const ContactCard(),
              const SizedBox(height: 8),
              OpenSourceCard(appVersion: _appVersion),
            ],
          ),
        ),
      ),
    );
  }
}
