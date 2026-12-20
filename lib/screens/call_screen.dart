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

import 'dart:async';

import 'package:flutter/material.dart';

import '../phone/phone_service.dart';
import 'dialpad.dart';

/// In-app call screen. CallKit (iOS) / the call notification (Android) also
/// show the system call UI; this screen
/// is what the user sees when they open the app during a call.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.phone});

  final PhoneService phone;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  Timer? _timer;
  DateTime? _connectedAt;
  bool _showKeypad = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = widget.phone.call.state;
      if ((s == 'active' || s == 'held' || s == 'heldByRemote') && _connectedAt == null) {
        _connectedAt = DateTime.now();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _status {
    final c = widget.phone.call;
    switch (c.state) {
      case 'incoming':
        return '着信中';
      case 'outgoing':
        return '呼び出し中…';
      case 'held':
        return '保留中';
      case 'heldByRemote':
        return '相手が保留中';
      case 'ended':
        return '通話終了';
      default:
        if (_connectedAt == null) return '通話中';
        final d = DateTime.now().difference(_connectedAt!);
        final m = d.inMinutes.toString().padLeft(2, '0');
        final s = (d.inSeconds % 60).toString().padLeft(2, '0');
        return '$m:$s';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.phone;
    final c = p.call;
    final incoming = c.state == 'incoming';
    final held = c.state == 'held';
    return Scaffold(
      backgroundColor: const Color(0xFF0D2B4E),
      body: SafeArea(
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white),
          child: Column(
            children: [
              const SizedBox(height: 48),
              Text(c.displayName.isEmpty ? '不明' : c.displayName,
                  style: const TextStyle(fontSize: 32, color: Colors.white)),
              if (c.remoteName.isNotEmpty && c.remote.isNotEmpty)
                Text(c.remote, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Text(_status, style: const TextStyle(fontSize: 18, color: Colors.white70)),
              const Spacer(),
              if (_showKeypad && !incoming)
                Theme(
                  data: ThemeData.dark(useMaterial3: true),
                  child: Dialpad(onDigit: p.sendDtmf),
                ),
              if (!incoming && !_showKeypad)
                Wrap(
                  spacing: 24,
                  runSpacing: 24,
                  alignment: WrapAlignment.center,
                  children: [
                    _RoundButton(
                      icon: c.muted ? Icons.mic_off : Icons.mic,
                      label: 'ミュート',
                      active: c.muted,
                      onTap: () => p.setMuted(!c.muted),
                    ),
                    _RoundButton(
                      icon: Icons.dialpad,
                      label: 'キーパッド',
                      onTap: () => setState(() => _showKeypad = true),
                    ),
                    _RoundButton(
                      icon: Icons.volume_up,
                      label: 'スピーカー',
                      active: c.speaker,
                      onTap: () => p.setSpeaker(!c.speaker),
                    ),
                    _RoundButton(
                      icon: Icons.pause,
                      label: '保留',
                      active: held,
                      onTap: () => p.setHeld(!held),
                    ),
                  ],
                ),
              if (_showKeypad)
                TextButton(
                  onPressed: () => setState(() => _showKeypad = false),
                  child: const Text('キーパッドを閉じる', style: TextStyle(color: Colors.white)),
                ),
              const SizedBox(height: 40),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  FloatingActionButton.large(
                    heroTag: 'hangup',
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    onPressed: c.state == 'ended' ? null : p.hangUp,
                    child: const Icon(Icons.call_end),
                  ),
                  if (incoming)
                    FloatingActionButton.large(
                      heroTag: 'answer',
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      onPressed: p.answer,
                      child: const Icon(Icons.call),
                    ),
                ],
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: active ? Colors.white : Colors.white24,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(icon, color: active ? const Color(0xFF0D2B4E) : Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
      ],
    );
  }
}
