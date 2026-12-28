import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Names from before the app was renamed that a person's saved data hangs on
/// (AGENTS.md, *The old name, and where it stays*).
void main() {
  test('Windows keeps its saved-data folder', () {
    // path_provider and flutter_secure_storage both read these two out of the
    // executable, for com.codingfries\Rift in %LocalAppData% and %AppData%.
    // Another name is an empty folder: signed out, with no servers and no key.
    final rc = File('windows/runner/Runner.rc').readAsStringSync();
    expect(rc, contains(r'VALUE "CompanyName", "com.codingfries" "\0"'));
    expect(rc, contains(r'VALUE "ProductName", "Rift" "\0"'));
  });

  test('the Mac keeps its bundle id, which names its folder and keychain', () {
    final config = File(
      'macos/Runner/Configs/AppInfo.xcconfig',
    ).readAsStringSync();
    expect(
      config,
      contains('PRODUCT_BUNDLE_IDENTIFIER = com.codingfries.rift\n'),
    );
  });

  test('updates keep the package id installed copies look for', () {
    final pack = File('scripts/vpk_pack.sh').readAsStringSync();
    expect(pack, contains('-u CodingFries.Rift '));
    expect(pack, contains('--aumid CodingFries.Rift '));
  });

  test('a running copy on Windows is handed links of both schemes', () {
    // Only a link the runner knows goes to the copy already open; another
    // brings its window forward and is lost.
    final runner = File('windows/runner/main.cpp').readAsStringSync();
    expect(runner, contains('L"rift:"'));
    expect(runner, contains('L"nightbarn:"'));
  });
}
