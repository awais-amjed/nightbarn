import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/central_auth_options.dart';

/// Any page can offer a `nightbarn://` link. Read for a session, one carrying
/// `#access_token=…` signed the person in to whoever wrote it, and their
/// backups went to that account.
void main() {
  test('a link never signs anybody in', () {
    expect(centralAuthOptions().detectSessionInUri, isFalse);
  });

  test('nothing else makes auth options of its own', () {
    final made = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (file.readAsStringSync().contains('FlutterAuthClientOptions('))
            file.path,
    ];
    expect(made, ['lib/logic/services/central_auth_options.dart']);
  });
}
