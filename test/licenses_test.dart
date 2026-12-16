import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:validphone/licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('license page lists ValidPhone (AGPL text) and the Linphone SDK', () async {
    OpenSource.register();
    final entries = await LicenseRegistry.licenses.toList();
    final packages = entries.expand((e) => e.packages).toSet();
    expect(packages, containsAll(['ValidPhone', 'Linphone SDK']));
    final app = entries.firstWhere((e) => e.packages.contains('ValidPhone'));
    final text = app.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('GNU AFFERO GENERAL PUBLIC LICENSE'));
    expect(text, contains(OpenSource.appSource));
  });
}
