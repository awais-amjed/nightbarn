// The vendored SDK's own transport, which is what is patched.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/src/core/transport.dart';

Map<String, dynamic> _section(List<(int, String)> ids) => {
  'ext': <dynamic>[
    for (final (id, uri) in ids) {'value': id, 'uri': uri},
  ],
};

void main() {
  // An id above 14 takes the two-byte form of an RTP header extension, with
  // which a viewer decoded a picture's keyframes only
  // (third_party/livekit_client/RIFT_PATCHES.md, patch 23).
  test('the dependency descriptor keeps to an id of one byte', () {
    final audio = _section([(1, 'urn:a'), (2, 'urn:b'), (3, 'urn:c')]);
    final video = _section([(14, 'urn:toffset'), (13, 'urn:o'), (4, 'urn:d')]);
    expect(Transport.ensureVideoDDExtension(video, [audio, video], 0), 5);
  });

  test('a two-byte id from an earlier offer is given up for a free one', () {
    final media = _section([(14, 'urn:a'), (1, 'urn:b')]);
    expect(Transport.ensureVideoDDExtension(media, [media], 16), 2);
  });

  test('with no id of one byte free, the next one past 15 is used', () {
    final media = _section([for (var id = 1; id <= 14; id++) (id, 'urn:$id')]);
    expect(Transport.ensureVideoDDExtension(media, [media], 0), 16);
  });
}
