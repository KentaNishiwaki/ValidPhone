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

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

/// Registration state of the SIP account.
enum RegState { none, progress, ok, failed, cleared }

/// Whether a closed / locked app can ring (push relay mode).
enum PushState { none, off, noToken, pending, ready }

/// What the UI needs to know about the current call.
class CallInfo {
  const CallInfo({
    required this.state,
    this.remote = '',
    this.remoteName = '',
    this.direction = '',
    this.muted = false,
    this.speaker = false,
    this.message = '',
  });

  /// idle | incoming | outgoing | active | held | heldByRemote | ended
  final String state;
  final String remote;
  final String remoteName;
  final String direction;
  final bool muted;
  final bool speaker;
  final String message;

  bool get isActive => state != 'idle' && state != 'ended';
  String get displayName => remoteName.isNotEmpty ? remoteName : remote;

  static const idle = CallInfo(state: 'idle');

  factory CallInfo.fromMap(Map<dynamic, dynamic> m) => CallInfo(
        state: m['state'] as String? ?? 'idle',
        remote: m['remote'] as String? ?? '',
        remoteName: m['remoteName'] as String? ?? '',
        direction: m['direction'] as String? ?? '',
        muted: m['muted'] as bool? ?? false,
        speaker: m['speaker'] as bool? ?? false,
        message: m['message'] as String? ?? '',
      );
}

/// One entry of the call history.
class CallLogEntry {
  const CallLogEntry({
    required this.id,
    required this.outgoing,
    required this.status,
    required this.remote,
    required this.remoteName,
    required this.start,
    required this.duration,
  });

  final String id;
  final bool outgoing;

  /// answered | missed | declined | canceled | answeredElsewhere
  final String status;
  final String remote;
  final String remoteName;
  final DateTime start;
  final Duration duration;

  bool get missed => !outgoing && status == 'missed';
  String get displayName => remoteName.isNotEmpty ? remoteName : (remote.isNotEmpty ? remote : '不明');

  factory CallLogEntry.fromMap(Map<dynamic, dynamic> m) => CallLogEntry(
        id: m['id'] as String? ?? '',
        outgoing: m['direction'] == 'outgoing',
        status: m['status'] as String? ?? 'answered',
        remote: m['remote'] as String? ?? '',
        remoteName: m['remoteName'] as String? ?? '',
        start: DateTime.fromMillisecondsSinceEpoch((m['startMs'] as num? ?? 0).toInt()),
        duration: Duration(seconds: (m['duration'] as num? ?? 0).toInt()),
      );
}

/// Account settings entered in the account screen.
class AccountSettings {
  AccountSettings({
    this.username = '',
    this.password = '',
    this.domain = '',
    this.authUserId = '',
    this.displayName = '',
    this.transport = 'udp',
    this.usePushProxy = false,
    this.proxyAddress = '',
  });

  /// Port of the push relay (Flexisip) next to the PBX.
  static const defaultProxyPort = 5070;

  /// `<SIP server host>:5070`: the push relay address used unless the user changes it.
  static String defaultProxyFor(String domain) {
    final host = domain.trim().split(':').first;
    return host.isEmpty ? '' : '$host:$defaultProxyPort';
  }

  String username;
  String password;
  String domain;
  String authUserId;
  String displayName;
  String transport;
  bool usePushProxy;
  String proxyAddress;

  factory AccountSettings.fromMap(Map<dynamic, dynamic> m) => AccountSettings(
        username: m['username'] as String? ?? '',
        domain: m['domain'] as String? ?? '',
        authUserId: m['authUserId'] as String? ?? '',
        displayName: m['displayName'] as String? ?? '',
        transport: m['transport'] as String? ?? 'udp',
        usePushProxy: m['usePushProxy'] as bool? ?? true,
        proxyAddress: m['proxyAddress'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {
        'username': username,
        'password': password,
        'domain': domain,
        'authUserId': authUserId,
        'displayName': displayName,
        'transport': transport,
        'usePushProxy': usePushProxy,
        'proxyAddress': proxyAddress,
      };
}

/// Talks to the native phone engine (Linphone, Swift on iOS / Kotlin on Android) over platform channels.
class PhoneService extends ChangeNotifier with WidgetsBindingObserver {
  PhoneService({MethodChannel? methods, EventChannel? events})
      : _methods = methods ?? const MethodChannel('jp.validcode.validphone/phone'),
        _events = events ?? const EventChannel('jp.validcode.validphone/phone_events');

  final MethodChannel _methods;
  final EventChannel _events;
  StreamSubscription<dynamic>? _sub;

  bool loaded = false;
  AccountSettings? account;
  RegState regState = RegState.none;
  String regMessage = '';
  PushState pushState = PushState.none;
  CallInfo call = CallInfo.idle;
  List<CallLogEntry> callLogs = const [];
  int missedCalls = 0;

  /// Set when the server rejected our credentials; the UI asks for the password.
  bool authFailed = false;

  Future<void> init() async {
    _sub = _events.receiveBroadcastStream().listen(_onEvent);
    WidgetsBinding.instance.addObserver(this);
    await _loadAccount();
    final c = await _methods.invokeMapMethod<String, dynamic>('getCall');
    if (c != null) call = CallInfo.fromMap(c);
    await _loadCallLogs();
    loaded = true;
    notifyListeners();
  }

  Future<void> _loadAccount() async {
    final acc = await _methods.invokeMapMethod<String, dynamic>('getAccount');
    if (acc != null) {
      account = AccountSettings.fromMap(acc);
      regState = _parseReg(acc['registration'] as String?);
      pushState = _parsePush(acc['push'] as String?);
    }
  }

  /// Back from background: show the current registration state right away
  /// (the native side also re-registers).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && loaded && account != null) {
      Future.wait([_loadAccount(), _loadCallLogs()]).then((_) => notifyListeners());
    }
  }

  Future<void> _loadCallLogs() async {
    final r = await _methods.invokeMapMethod<String, dynamic>('getCallLogs');
    if (r == null) return;
    callLogs = [
      for (final m in (r['logs'] as List? ?? const []))
        if (m is Map) CallLogEntry.fromMap(m),
    ];
    missedCalls = (r['missed'] as num? ?? 0).toInt();
  }

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    switch (e['type']) {
      case 'registration':
        regState = _parseReg(e['state'] as String?);
        regMessage = e['message'] as String? ?? '';
        if (e['push'] is String) pushState = _parsePush(e['push'] as String);
        if (e['authFailed'] == true) authFailed = true;
        if (regState == RegState.ok) authFailed = false;
      case 'callLogs':
        missedCalls = (e['missed'] as num? ?? missedCalls).toInt();
        _loadCallLogs().then((_) => notifyListeners());
      case 'call':
        call = CallInfo.fromMap(e);
        if (call.state == 'ended') {
          // Show "ended" briefly, then go back to idle.
          Future.delayed(const Duration(seconds: 1), () {
            if (call.state == 'ended') {
              call = CallInfo.idle;
              notifyListeners();
            }
          });
        }
    }
    notifyListeners();
  }

  RegState _parseReg(String? s) => switch (s) {
        'ok' => RegState.ok,
        'progress' => RegState.progress,
        'failed' => RegState.failed,
        'cleared' => RegState.cleared,
        _ => RegState.none,
      };

  PushState _parsePush(String? s) => switch (s) {
        'off' => PushState.off,
        'noToken' => PushState.noToken,
        'pending' => PushState.pending,
        'ready' => PushState.ready,
        _ => PushState.none,
      };

  Future<void> saveAccount(AccountSettings s) async {
    await _methods.invokeMethod('saveAccount', s.toMap());
    account = s..password = '';
    authFailed = false;
    regState = RegState.progress;
    notifyListeners();
  }

  Future<void> updatePassword(String password) async {
    authFailed = false;
    regState = RegState.progress;
    notifyListeners();
    await _methods.invokeMethod('updatePassword', {'password': password});
  }

  Future<void> removeAccount() async {
    await _methods.invokeMethod('removeAccount');
    account = null;
    regState = RegState.none;
    pushState = PushState.none;
    notifyListeners();
  }

  Future<void> dial(String number) => _methods.invokeMethod('call', {'number': number});
  Future<void> hangUp() => _methods.invokeMethod('hangUp');
  Future<void> answer() => _methods.invokeMethod('answer');
  Future<void> setMuted(bool v) => _methods.invokeMethod('setMuted', {'muted': v});
  Future<void> setHeld(bool v) => _methods.invokeMethod('setHeld', {'held': v});
  Future<void> setSpeaker(bool v) => _methods.invokeMethod('setSpeaker', {'on': v});
  Future<void> sendDtmf(String d) => _methods.invokeMethod('sendDtmf', {'digit': d});

  Future<void> deleteCallLog(CallLogEntry e) async {
    callLogs = [for (final l in callLogs) if (l.id != e.id) l];
    notifyListeners();
    await _methods.invokeMethod('deleteCallLog', {'id': e.id});
  }

  Future<void> clearCallLogs() async {
    callLogs = const [];
    missedCalls = 0;
    notifyListeners();
    await _methods.invokeMethod('clearCallLogs');
  }

  /// The user looked at the history: clear the missed-call badge.
  Future<void> resetMissedCalls() async {
    if (missedCalls == 0) return;
    missedCalls = 0;
    notifyListeners();
    await _methods.invokeMethod('resetMissedCalls');
  }

  Future<Map<String, dynamic>?> version() =>
      _methods.invokeMapMethod<String, dynamic>('getVersion');

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }
}
