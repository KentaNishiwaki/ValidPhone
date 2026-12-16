import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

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
