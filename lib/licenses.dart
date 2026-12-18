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

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Open source notices for ValidPhone and the native libraries it ships.
/// Flutter / Dart packages register their own licenses automatically;
/// these entries add the app itself and the Linphone SDK (native, iOS and Android).
class OpenSource {
  static const appLegalese = 'Copyright (C) 2026 Valid Code Co., Ltd.\n'
      'Licensed under the GNU Affero General Public License v3.0.';
  static const appSource = 'https://github.com/KentaNishiwaki/ValidPhone';
  static const linphoneSource = 'https://gitlab.linphone.org/BC/public/linphone-sdk';

  /// Native components bundled through the Linphone SDK 5.5 (iOS and Android).
  /// (name, copyright holder, license)
  static const components = <(String, String, String)>[
    ('liblinphone, mediastreamer2, oRTP, belle-sip, bctoolbox, belr, belcard, bzrtp, lime',
        'Belledonne Communications SARL', 'AGPL-3.0'),
    ('Mbed TLS', 'The Mbed TLS Contributors', 'Apache-2.0'),
    ('libSRTP', 'Cisco Systems, Inc.', 'BSD-3-Clause'),
    ('decaf (Ed448-Goldilocks)', 'Cryptography Research, Inc.', 'MIT'),
    ('Opus', 'Xiph.Org Foundation and contributors', 'BSD-3-Clause'),
    ('Speex', 'Xiph.Org Foundation, Jean-Marc Valin', 'BSD-3-Clause'),
    ('GSM 06.10 codec', 'Jutta Degener, Carsten Bormann', 'GSM permissive license'),
    ('WebRTC AEC / VAD', 'The WebRTC project authors (Google)', 'BSD-3-Clause'),
    ('Kiss FFT', 'Mark Borgerding', 'BSD-3-Clause'),
    ('libvpx', 'The WebM project authors (Google)', 'BSD-3-Clause'),
    ('OpenH264', 'Cisco Systems, Inc.', 'BSD-2-Clause'),
    ('opencore-amr / vo-amrwbenc', 'PacketVideo, VisualOn, The Android Open Source Project', 'Apache-2.0'),
    ('codec2', 'David Rowe and contributors', 'LGPL-2.1'),
    ('libxml2', 'Daniel Veillard and contributors', 'MIT'),
    ('SQLite', '(public domain)', 'Public Domain'),
    ('SOCI', 'Maciej Sobczak and contributors', 'BSL-1.0'),
    ('jsoncpp', 'Baptiste Lepilleur and contributors', 'MIT'),
    ('zlib', 'Jean-loup Gailly, Mark Adler', 'Zlib'),
  ];

  /// Libraries used only by the Android version. (name, copyright holder, license)
  static const androidComponents = <(String, String, String)>[
    ('AndroidX Core', 'The Android Open Source Project', 'Apache-2.0'),
    ('Firebase Cloud Messaging SDK', 'Google LLC', 'Apache-2.0'),
  ];

  static bool _registered = false;

  /// Adds the entries above to Flutter's license page (showLicensePage).
  static void register() {
    if (_registered) return;
    _registered = true;
    LicenseRegistry.addLicense(() async* {
      final agpl = await rootBundle.loadString('LICENSE');
      yield LicenseEntryWithLineBreaks(
        ['ValidPhone'],
        '$appLegalese\n\nSource code: $appSource\n\n$agpl',
      );
      yield LicenseEntryWithLineBreaks(
        ['Linphone SDK'],
        'Linphone SDK 5.5 (liblinphone and related libraries)\n'
        'Copyright (C) Belledonne Communications SARL\n'
        'Licensed under the GNU Affero General Public License v3.0.\n'
        'Source code: $linphoneSource\n\n'
        'Bundled third-party components:\n'
        '${components.map((c) => '- ${c.$1}: ${c.$3} (${c.$2})').join('\n')}',
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        yield LicenseEntryWithLineBreaks(
          ['Android libraries'],
          androidComponents.map((c) => '${c.$1}\nCopyright (C) ${c.$2}\nLicense: ${c.$3}').join('\n\n'),
        );
      }
    });
  }
}

