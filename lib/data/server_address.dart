/// Which server addresses somebody is warned of before joining, and how one
/// is shown.
library;

/// What somebody reads before joining or making a server at [url], an
/// [isUnprotectedAddress]. They may go on: it is their call to make.
String unprotectedWarning(String url) =>
    '${shownServerAddress(url)} is not protected. Somebody between you and '
    'the server could pretend to be it and use your account there. Go on only '
    'if you know this server and trust the network.';

/// Why a join stopped at an [isUnprotectedAddress] nobody was warned of: the
/// server could not say where the join would go until it was under way.
const unprotectedAddressText =
    "This server's address starts with http://, which is not protected. Open "
    'its invite again to see the details and join.';

/// Whether [url] is plain `http://` to somewhere outside a private network.
///
/// The keys somebody has on a server come from its host alone, so
/// `http://name` and `https://name` are the same person. Without a
/// certificate anybody between here and there can answer as that name, and a
/// link is enough to send somebody to them. Inside a private network, or on a
/// name only such a network gives out, there is no certificate to be had, and
/// a server there is a home or a test one.
bool isUnprotectedAddress(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null && uri.scheme == 'http' && !_isPrivateHost(uri.host);
}

/// [url] as somebody about to join should see it: the host alone when it is
/// an ordinary `https` one, otherwise with the port or the `http://` that
/// sets it apart from the server they may think it is.
String shownServerAddress(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  final address = uri.hasPort ? '$host:${uri.port}' : host;
  return uri.scheme == 'http' ? 'http://$address' : address;
}

/// Endings no public name can have.
const _privateEndings = [
  '.local',
  '.lan',
  '.home',
  '.internal',
  '.home.arpa',
  '.localhost',
];

bool _isPrivateHost(String host) {
  final name = host.toLowerCase();
  if (name.contains(':')) return _isPrivateIpv6(name);
  // Only plain letters and digits: a resolver may read other characters, a
  // full-width dot among them, as something else than this does.
  if (!RegExp(r'^[a-z0-9_-]+(\.[a-z0-9_-]+)*$').hasMatch(name)) return false;
  // A last part that is a number makes the whole an address, in spellings a
  // resolver reads and a person does not (134744072 is 8.8.8.8).
  if (RegExp(r'^(\d+|0x[0-9a-f]*)$').hasMatch(name.split('.').last)) {
    return _isPrivateIpv4(name);
  }
  return !name.contains('.') || _privateEndings.any(name.endsWith);
}

bool _isPrivateIpv4(String host) {
  // No leading zeros, which some resolvers read as octal.
  final parts = RegExp(
    r'^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$',
  ).firstMatch(host);
  if (parts == null) return false;
  final [a, b, c, d] = [
    for (var i = 1; i <= 4; i++) int.parse(parts.group(i)!),
  ];
  if ([a, b, c, d].any((part) => part > 255)) return false;
  return a == 10 ||
      a == 127 ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168) ||
      (a == 169 && b == 254) ||
      // Shared address space, which Tailscale and NetBird hand out.
      (a == 100 && b >= 64 && b <= 127);
}

bool _isPrivateIpv6(String host) {
  final List<int> bytes;
  try {
    bytes = Uri.parseIPv6Address(host.split('%').first);
  } on FormatException {
    return false;
  }
  final loopback = bytes.take(15).every((b) => b == 0) && bytes.last == 1;
  return loopback ||
      (bytes[0] & 0xfe) == 0xfc ||
      (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
}
