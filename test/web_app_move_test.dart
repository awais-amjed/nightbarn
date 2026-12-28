import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/web_app_move.dart';

void main() {
  test('each old address has its own new one', () {
    expect(
      webAppMovedTo(Uri.parse('https://web.joinrift.app/#/onboarding')),
      Uri.parse('https://web.nightbarn.app/'),
    );
    expect(
      webAppMovedTo(Uri.parse('https://beta-web.joinrift.app/')),
      Uri.parse('https://beta-web.nightbarn.app/'),
    );
  });

  test('anywhere else stays put', () {
    for (final page in [
      'https://web.nightbarn.app/',
      'https://beta-web.nightbarn.app/#/settings',
      // Somebody's own copy of the web app.
      'https://chat.example.com/',
      'http://localhost:8090/',
      // A native build's Uri.base: the folder it was started from.
      'file:///home/alex/',
    ]) {
      expect(webAppMovedTo(Uri.parse(page)), isNull, reason: page);
    }
  });
}
