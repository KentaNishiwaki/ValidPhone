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
import 'package:url_launcher/url_launcher.dart';

import '../licenses.dart';

/// Valid Code contact details and the note about the push relay server,
/// shown at the bottom of the account screen.
class ContactCard extends StatelessWidget {
  const ContactCard({super.key});

  static const company = 'Valid Code Co., Ltd.';
  static const address =
      'Shin-Osaka Hankyu Building 3F, 1-1-1 Miyahara,\nYodogawa-ku, Osaka City, 532-0003, Japan';
  static const tel = '+81-90-7752-2972';
  static const email = 'k.nishiwaki@validcode.jp';

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('開けませんでした: ${uri.path}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card.filled(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.notifications_active_outlined, size: 20, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text('プッシュ着信について', style: theme.textTheme.titleSmall),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'アプリを閉じていても着信するには、プッシュ中継サーバーが必要です。\n'
                  'ご自身で構築できる場合は、「詳細設定」の「プッシュ中継サーバー」に指定してください。\n'
                  '構築や運用のサポートが必要な場合は、お電話ください。お見積りと構成のご提案をいたします。',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card.outlined(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('お問い合わせ', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Text(company, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(address, style: muted),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.phone_outlined),
                  title: const Text(tel),
                  onTap: () => _open(context, Uri(scheme: 'tel', path: tel.replaceAll('-', ''))),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.mail_outline),
                  title: const Text(email),
                  onTap: () => _open(
                    context,
                    Uri(scheme: 'mailto', path: email, query: 'subject=${Uri.encodeComponent('ValidPhoneについて')}'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Open source notice required by the AGPL (app + Linphone SDK), in English.
class OpenSourceCard extends StatelessWidget {
  const OpenSourceCard({super.key, this.appVersion = ''});

  final String appVersion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Open Source Licenses', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            const Text(
              'ValidPhone is free software: you can redistribute it and/or modify it under the terms of '
              'the GNU Affero General Public License, version 3 or (at your option) any later version '
              '(AGPL-3.0-or-later). It is distributed in the hope '
              'that it will be useful, but WITHOUT ANY WARRANTY.',
            ),
            const SizedBox(height: 4),
            Text(OpenSource.appLegalese.split('\n').first, style: small),
            const SizedBox(height: 8),
            const Text(
              'This app uses the Linphone SDK (liblinphone 5.5), Copyright (C) Belledonne Communications SARL, '
              'licensed under the AGPL-3.0. Linphone is a registered trademark of Belledonne Communications.',
            ),
            const SizedBox(height: 8),
            Text('Bundled components', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            for (final c in OpenSource.components)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('• ${c.$1} — ${c.$3}', style: small),
              ),
            Text('• Flutter and Dart packages — see "All licenses"', style: small),
            const SizedBox(height: 4),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.code),
              title: const Text('Source code (ValidPhone)'),
              subtitle: const Text(OpenSource.appSource),
              onTap: () => launchUrl(Uri.parse(OpenSource.appSource)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.code),
              title: const Text('Source code (Linphone SDK)'),
              subtitle: const Text(OpenSource.linphoneSource),
              onTap: () => launchUrl(Uri.parse(OpenSource.linphoneSource)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.description_outlined),
              title: const Text('All licenses'),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'ValidPhone',
                applicationVersion: appVersion,
                applicationLegalese: OpenSource.appLegalese,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
