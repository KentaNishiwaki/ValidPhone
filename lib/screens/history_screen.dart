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

import '../phone/phone_service.dart';

/// Call history: incoming / outgoing / missed, grouped by day.
/// Tap a row to call back, swipe left to delete it.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key, required this.phone, required this.onCall});

  final PhoneService phone;
  final void Function(String number) onCall;

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  bool _missedOnly = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.phone,
      builder: (context, _) {
        final all = widget.phone.callLogs;
        final logs = _missedOnly ? all.where((l) => l.missed).toList() : all;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('すべて'),
                    selected: !_missedOnly,
                    onSelected: (_) => setState(() => _missedOnly = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('不在着信'),
                    selected: _missedOnly,
                    onSelected: (_) => setState(() => _missedOnly = true),
                  ),
                ],
              ),
            ),
            Expanded(child: logs.isEmpty ? _empty(context) : _list(context, logs)),
          ],
        );
      },
    );
  }

  Widget _empty(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(_missedOnly ? '不在着信はありません' : '通話履歴はありません',
                style: TextStyle(color: Theme.of(context).colorScheme.outline)),
          ],
        ),
      );

  Widget _list(BuildContext context, List<CallLogEntry> logs) {
    // Flatten into day headers + rows.
    final items = <Object>[];
    DateTime? day;
    for (final l in logs) {
      final d = DateTime(l.start.year, l.start.month, l.start.day);
      if (day != d) {
        items.add(d);
        day = d;
      }
      items.add(l);
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is DateTime) return _DayHeader(day: item);
        final l = item as CallLogEntry;
        return Dismissible(
          key: ValueKey('${l.id}-${l.start.millisecondsSinceEpoch}'),
          direction: l.id.isEmpty ? DismissDirection.none : DismissDirection.endToStart,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) => widget.phone.deleteCallLog(l),
          child: _CallLogTile(
            log: l,
            canCall: widget.phone.regState == RegState.ok && l.remote.isNotEmpty,
            onCall: () => widget.onCall(l.remote),
          ),
        );
      },
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        formatDay(day, DateTime.now()),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _CallLogTile extends StatelessWidget {
  const _CallLogTile({required this.log, required this.canCall, required this.onCall});

  final CallLogEntry log;
  final bool canCall;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, Color color, String kind) = switch (log) {
      CallLogEntry(missed: true) => (Icons.call_missed, Colors.red, '不在着信'),
      CallLogEntry(outgoing: true, status: 'answered') => (Icons.call_made, Colors.blue, '発信'),
      CallLogEntry(outgoing: true) => (Icons.call_made, scheme.outline, '発信(応答なし)'),
      CallLogEntry(status: 'declined') => (Icons.call_end, scheme.outline, '着信(拒否)'),
      CallLogEntry(status: 'answeredElsewhere') => (Icons.call_received, scheme.outline, '着信(他の端末で応答)'),
      _ => (Icons.call_received, Colors.green, '着信'),
    };
    final details = [
      if (log.remoteName.isNotEmpty && log.remote.isNotEmpty) '内線 ${log.remote}',
      kind,
      if (log.status == 'answered' && log.duration > Duration.zero) formatDuration(log.duration),
    ].join(' · ');

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        log.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: log.missed ? const TextStyle(color: Colors.red, fontWeight: FontWeight.w600) : null,
      ),
      subtitle: Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(formatTime(log.start), style: Theme.of(context).textTheme.bodySmall),
          IconButton(
            icon: const Icon(Icons.call),
            color: Colors.green,
            tooltip: 'かけ直す',
            onPressed: canCall ? onCall : null,
          ),
        ],
      ),
      onTap: canCall ? onCall : null,
    );
  }
}

const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];

/// "今日" / "昨日" / "12月14日(日)" / "2025年12月14日(日)"
String formatDay(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return '今日';
  if (diff == 1) return '昨日';
  final w = _weekdays[day.weekday - 1];
  final md = '${day.month}月${day.day}日($w)';
  return day.year == now.year ? md : '${day.year}年$md';
}

String formatTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "45秒" / "3分12秒" / "1時間02分"
String formatDuration(Duration d) {
  if (d.inHours > 0) return '${d.inHours}時間${(d.inMinutes % 60).toString().padLeft(2, '0')}分';
  if (d.inMinutes > 0) return '${d.inMinutes}分${(d.inSeconds % 60).toString().padLeft(2, '0')}秒';
  return '${d.inSeconds}秒';
}
